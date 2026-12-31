class_name Bindings
extends RefCounted
## Which key, mouse button or pad button does what, and the only place that changes the input map after the start. The defaults are what
## project.godot and `PadLayout` say; `UserSettings.key_bindings` and `pad_bindings` hold only what the player changed. An action has one
## binding on each device. A binding is a short text, also in the settings file: "key:86" (the position of the key, whatever its label), "mouse:4",
## "button:2", "axis:5" (a trigger), "" for none.

enum {KEYS, PAD}

## What can be bound, per device. Pause and what works the menus is missing on purpose: nobody can lock themselves out.
const ACTIONS: Array[Array] = [
	[&"move_forward", &"move_left", &"move_back", &"move_right", &"jump", &"sprint", &"crouch_toggle", &"crouch", &"dodge", &"fire", &"aim",
		&"reload", &"use", &"last_weapon", &"weapon_next", &"weapon_prev", &"slot_1", &"slot_2", &"slot_3", &"scoreboard",
		&"toggle_third_person", &"dev_console", &"dev_menu"],
	[&"jump", &"pad_sprint", &"crouch_toggle", &"crouch", &"dodge", &"fire", &"aim", &"pad_use_or_reload",
		&"reload", &"use", &"last_weapon", &"pad_next_weapon", &"weapon_prev", &"pad_slot_1", &"pad_slot_2", &"pad_slot_3", &"scoreboard",
		&"toggle_third_person"],
]
## Never given to an action: they pause, and switch to full screen.
const FIXED: Array[String] = ["key:4194305", "key:4194342", "button:6"] # Escape, F11, Start.
## Work only while held down, which a notch of the wheel cannot be.
const HELD: Array[StringName] = [&"move_forward", &"move_left", &"move_back", &"move_right", &"sprint", &"crouch", &"scoreboard"]
const WHEEL: Array[MouseButton] = [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
## These work in the menus too and take their key away from them.
const IN_MENUS: Array[StringName] = [&"dev_console", &"dev_menu"]
const MENU_ACTIONS: Array[StringName] = [&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_focus_next"]
const MOUSE_NAMES: Dictionary[MouseButton, String] = {
	MOUSE_BUTTON_LEFT: "LEFT MOUSE", MOUSE_BUTTON_RIGHT: "RIGHT MOUSE", MOUSE_BUTTON_MIDDLE: "MIDDLE MOUSE",
	MOUSE_BUTTON_WHEEL_UP: "WHEEL UP", MOUSE_BUTTON_WHEEL_DOWN: "WHEEL DOWN", MOUSE_BUTTON_WHEEL_LEFT: "WHEEL LEFT",
	MOUSE_BUTTON_WHEEL_RIGHT: "WHEEL RIGHT", MOUSE_BUTTON_XBUTTON1: "MOUSE 4", MOUSE_BUTTON_XBUTTON2: "MOUSE 5",
}

## Trigger -> action. `InputDevice` turns them into presses.
static var triggers: Dictionary[JoyAxis, StringName] = {}
## The controls page waits for a key: nothing else may act on it.
static var capturing: bool = false

static var _defaults: Array[Dictionary] = [{}, {}]
static var _bound: Array[Dictionary] = [{}, {}]


## Reads the defaults from the input map. Once, before anything is changed.
static func read_defaults() -> void:
	if not _defaults[KEYS].is_empty():
		return
	for device: int in ACTIONS.size():
		for action: StringName in ACTIONS[device]:
			_defaults[device][action] = _find_event(device, action)
		_bound[device] = _defaults[device].duplicate()
	_list_triggers()


## Brings the input map to the defaults with these changes. Touches only actions whose binding becomes another. False: nothing did.
static func apply(keys: Dictionary, pad: Dictionary) -> bool:
	var changed: Dictionary[StringName, bool] = {}
	for device: int in ACTIONS.size():
		var saved: Dictionary = keys if device == KEYS else pad
		for action: StringName in ACTIONS[device]:
			var code: String = _read(device, action, saved)
			if code != _bound[device][action]:
				_bound[device][action] = code
				changed[action] = true
	for action: StringName in changed:
		InputMap.action_erase_events(action)
		for device: int in ACTIONS.size():
			var event: InputEvent = make_event(_bound[device].get(action, ""))
			if event != null and not event is InputEventJoypadMotion:
				InputMap.action_add_event(action, event)
		if Input.is_action_pressed(action):
			Input.action_release(action) # Its old key may still be down, and nobody would hear it being let go.
	_list_triggers()
	return not changed.is_empty()


static func get_bound(device: int, action: StringName) -> String:
	return _bound[device].get(action, "")


static func get_default(device: int, action: StringName) -> String:
	return _defaults[device].get(action, "")


## The other action that has this binding, or "".
static func find_owner(device: int, code: String, besides: StringName) -> StringName:
	if not code.is_empty():
		for action: StringName in _bound[device]:
			if action != besides and _bound[device][action] == code:
				return action
	return &""


## A copy of `saved` with these actions bound anew. What is as it comes is not saved, so that it follows the defaults of later versions.
static func with_changes(device: int, saved: Dictionary, changes: Dictionary) -> Dictionary:
	var result: Dictionary = saved.duplicate()
	for action: StringName in changes:
		result.erase(String(action))
		if changes[action] != get_default(device, action):
			result[String(action)] = changes[action]
	return result


## Why this action cannot have this binding, or "".
static func why_not(action: StringName, code: String) -> String:
	if FIXED.has(code):
		return "%s ALWAYS DOES THE SAME" % get_label(code)
	var event: InputEvent = make_event(code)
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and WHEEL.has(button.button_index) and HELD.has(action):
		return "THE WHEEL CANNOT BE HELD DOWN"
	if IN_MENUS.has(action) and _works_menus(event):
		return "%s WORKS THE MENUS" % get_label(code)
	return ""


## The binding that this event presses or lets go, "" if it cannot be one.
static func get_code(event: InputEvent) -> String:
	var code: String = ""
	if event is InputEventKey:
		code = "key:%d" % (event as InputEventKey).physical_keycode
	elif event is InputEventMouseButton:
		code = "mouse:%d" % (event as InputEventMouseButton).button_index
	elif event is InputEventJoypadButton:
		code = "button:%d" % (event as InputEventJoypadButton).button_index
	elif event is InputEventJoypadMotion:
		code = "axis:%d" % (event as InputEventJoypadMotion).axis
	return code if make_event(code) != null else ""


## The event for the input map, null for anything that is not a binding.
static func make_event(code: String) -> InputEvent:
	var number: int = code.get_slice(":", 1).to_int()
	var event: InputEvent = null
	match code.get_slice(":", 0):
		"key" when number > 0:
			event = InputEventKey.new()
			(event as InputEventKey).physical_keycode = number as Key
		"mouse" when MOUSE_NAMES.has(number):
			event = InputEventMouseButton.new()
			(event as InputEventMouseButton).button_index = number as MouseButton
		"button" when PadLayout.BUTTON_NAMES.has(number):
			event = InputEventJoypadButton.new()
			(event as InputEventJoypadButton).button_index = number as JoyButton
		"axis" when PadLayout.TRIGGER_NAMES.has(number):
			event = InputEventJoypadMotion.new()
			(event as InputEventJoypadMotion).axis = number as JoyAxis
	if event != null:
		event.device = -1 # Any.
	return event


## "V", "LEFT MOUSE", "LB" or "" for none.
static func get_label(code: String) -> String:
	var event: InputEvent = make_event(code)
	if event is InputEventKey:
		return _get_key_label((event as InputEventKey).physical_keycode)
	if event is InputEventMouseButton:
		return MOUSE_NAMES[(event as InputEventMouseButton).button_index]
	if event is InputEventJoypadButton:
		return PadLayout.BUTTON_NAMES[(event as InputEventJoypadButton).button_index]
	return PadLayout.TRIGGER_NAMES[(event as InputEventJoypadMotion).axis] if event != null else ""


## What the player's own keyboard has printed on the key in this place.
static func _get_key_label(place: Key) -> String:
	var key: Key = place
	if DisplayServer.get_name() != "headless":
		key = DisplayServer.keyboard_get_label_from_physical(place)
		if key == KEY_NONE:
			key = place
	if key == KEY_SPACE or key & KEY_SPECIAL:
		return OS.get_keycode_string(key).to_upper()
	return String.chr(key).to_upper()


## What was saved, or the default if there is nothing or nothing that makes sense.
static func _read(device: int, action: StringName, saved: Dictionary) -> String:
	var code: Variant = saved.get(String(action))
	if not code is String:
		return get_default(device, action)
	if (code as String).is_empty():
		return ""
	var event: InputEvent = make_event(code)
	var fits: bool = event is InputEventKey or event is InputEventMouseButton if device == KEYS \
			else event is InputEventJoypadButton or event is InputEventJoypadMotion
	return code if fits and why_not(action, code).is_empty() else get_default(device, action)


static func _find_event(device: int, action: StringName) -> String:
	if device == PAD and PadLayout.TRIGGERS.has(action):
		return "axis:%d" % PadLayout.TRIGGERS[action]
	for event: InputEvent in InputMap.action_get_events(action):
		if (event is InputEventJoypadButton) == (device == PAD):
			return get_code(event)
	return ""


static func _works_menus(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).button_index != MOUSE_BUTTON_MIDDLE and (event as InputEventMouseButton).button_index < MOUSE_BUTTON_XBUTTON1
	if event is InputEventKey:
		var key: InputEventKey = InputEventKey.new() # As a keyboard sends it. The menus go by the keycode.
		key.keycode = (event as InputEventKey).physical_keycode
		return MENU_ACTIONS.any(func(action: StringName) -> bool: return key.is_action(action))
	return false


static func _list_triggers() -> void:
	triggers.clear()
	for action: StringName in _bound[PAD]:
		var event: InputEventJoypadMotion = make_event(_bound[PAD][action]) as InputEventJoypadMotion
		if event != null:
			triggers[event.axis] = action

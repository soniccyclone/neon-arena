class_name PadLayout
extends RefCounted
## What every gamepad button does: the one place to change it. `install()` adds the buttons to the input map next to the keys
## from project.godot. Buttons are named by position with the letters of an Xbox pad (A is the lowest).
## The sticks are read in `PadInput`: left moves, right looks.

## Action -> button. Actions that start with `pad_` exist only here, where a pad must do something else than the keys do.
const BUTTONS: Dictionary[StringName, JoyButton] = {
	&"jump": JOY_BUTTON_A,
	&"crouch_toggle": JOY_BUTTON_B,
	&"pad_use_or_reload": JOY_BUTTON_X,
	&"last_weapon": JOY_BUTTON_Y,
	&"dodge": JOY_BUTTON_LEFT_SHOULDER,
	&"pad_next_weapon": JOY_BUTTON_RIGHT_SHOULDER,
	&"pad_sprint": JOY_BUTTON_LEFT_STICK,
	&"pad_slot_1": JOY_BUTTON_DPAD_LEFT,
	&"pad_slot_2": JOY_BUTTON_DPAD_UP,
	&"pad_slot_3": JOY_BUTTON_DPAD_RIGHT,
	&"pause": JOY_BUTTON_START,
	&"scoreboard": JOY_BUTTON_BACK,
	# Menus. Godot itself moves the focus with the D-pad and the left stick.
	&"ui_accept": JOY_BUTTON_A,
	&"ui_cancel": JOY_BUTTON_B,
}
## Action -> trigger. `InputDevice` turns them into presses.
const TRIGGERS: Dictionary[StringName, JoyAxis] = {
	&"fire": JOY_AXIS_TRIGGER_RIGHT,
	&"aim": JOY_AXIS_TRIGGER_LEFT,
}
## The pad's own version of an action, for prompts.
const PAD_VERSIONS: Dictionary[StringName, StringName] = {
	&"use": &"pad_use_or_reload", &"reload": &"pad_use_or_reload", &"sprint": &"pad_sprint",
	&"weapon_next": &"pad_next_weapon", &"slot_1": &"pad_slot_1", &"slot_2": &"pad_slot_2", &"slot_3": &"pad_slot_3",
}
const BUTTON_NAMES: Dictionary[JoyButton, String] = {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_DPAD_UP: "D-PAD UP", JOY_BUTTON_DPAD_DOWN: "D-PAD DOWN", JOY_BUTTON_DPAD_LEFT: "D-PAD LEFT", JOY_BUTTON_DPAD_RIGHT: "D-PAD RIGHT",
	JOY_BUTTON_START: "START", JOY_BUTTON_BACK: "BACK",
}
const TRIGGER_NAMES: Dictionary[JoyAxis, String] = {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}


static func install() -> void:
	for action: StringName in BUTTONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.device = -1 # Any pad.
		event.button_index = BUTTONS[action]
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)


## "X", "LB", "RT", or "" for an action the pad does not have.
static func get_label(action: StringName) -> String:
	var own: StringName = PAD_VERSIONS.get(action, action)
	if TRIGGERS.has(own):
		return TRIGGER_NAMES[TRIGGERS[own]]
	return BUTTON_NAMES[BUTTONS[own]] if BUTTONS.has(own) else ""

class_name ControlsPage
extends VBoxContainer
## The list of controls, for the device used last. The names come from the input map and `PadLayout`.

## What it does, the actions whose keys are named, what a pad shows: an action, or plain text for the sticks.
const ROWS: Array[Array] = [
	["MOVE", [&"move_forward", &"move_left", &"move_back", &"move_right"], "LEFT STICK"],
	["LOOK", [], "RIGHT STICK"],
	["FIRE", [&"fire"], &"fire"],
	["IRON SIGHTS, SCOPE", [&"aim"], &"aim"],
	["JUMP", [&"jump"], &"jump"],
	["SPRINT", [&"sprint"], &"sprint"],
	["CROUCH, SLIDE IN A SPRINT", [&"crouch_toggle", &"crouch"], &"crouch_toggle"],
	["DODGE ROLL", [&"dodge"], &"dodge"],
	["RELOAD", [&"reload"], &"reload"],
	["TAKE A WEAPON", [&"use"], &"use"],
	["LAST WEAPON", [&"last_weapon"], &"last_weapon"],
	["NEXT WEAPON", [&"weapon_next"], &"weapon_next"],
	["PRIMARY WEAPON", [&"slot_1"], &"slot_1"],
	["SECONDARY WEAPON", [&"slot_2"], &"slot_2"],
	["MELEE WEAPON", [&"slot_3"], &"slot_3"],
	["SCOREBOARD", [&"scoreboard"], &"scoreboard"],
	["THIRD-PERSON VIEW", [&"toggle_third_person"], "ONLY ON THE KEYBOARD"],
	["PAUSE", [&"pause"], &"pause"],
]
const FONT_SIZE: int = 17

var _heading: Label = MenuStyle.label("", FONT_SIZE, MenuStyle.AMBER)
var _names: Array[Label] = []


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	add_child(_heading)
	for row: Array in ROWS:
		var line: HBoxContainer = MenuStyle.row(16)
		var title: Label = MenuStyle.label(row[0], FONT_SIZE, HudStyle.DIM)
		title.custom_minimum_size.x = 320
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.add_child(title)
		var name_label: Label = MenuStyle.label("", FONT_SIZE)
		name_label.custom_minimum_size.x = 260
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.add_child(name_label)
		add_child(line)
		_names.append(name_label)
	InputDevice.changed.connect(_update)
	_update()


## What the list says for the row with this title.
func get_shown(title: String) -> String:
	for i: int in ROWS.size():
		if ROWS[i][0] == title:
			return _names[i].text
	return ""


func _update() -> void:
	_heading.text = "CONTROLLER" if InputDevice.using_pad else "KEYBOARD AND MOUSE"
	for i: int in ROWS.size():
		_names[i].text = _get_pad_name(ROWS[i][2]) if InputDevice.using_pad else _get_key_names(ROWS[i][1])


static func _get_pad_name(what: Variant) -> String:
	return PadLayout.get_label(what) if what is StringName else what


static func _get_key_names(actions: Array) -> String:
	if actions.is_empty():
		return "MOUSE"
	return "  ".join(actions.map(InputDevice.get_key_name))

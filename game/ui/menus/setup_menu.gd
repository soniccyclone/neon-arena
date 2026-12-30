class_name SetupMenu
extends MenuScreen
## Match setup. To add an option: add its values to `App.CHOICES`, a default to `App.options`,
## a row here, and use it in `App._apply_config`.

const ROWS: Array[Dictionary] = [
	{"key": &"map", "title": "MAP", "labels": ["LIGHTHOUSE", "ROOFTOPS"]},
	{"key": &"kill_limit", "title": "KILL LIMIT", "labels": ["25", "50", "75", "100", "150"]},
	{"key": &"time_limit_min", "title": "TIME LIMIT", "labels": ["5 MIN", "10 MIN", "15 MIN", "20 MIN"]},
	{"key": &"difficulty", "title": "BOT SKILL", "labels": ["EASY", "NORMAL", "HARD"]},
	{"key": &"team", "title": "TEAM", "labels": ["CYAN", "AMBER", "AUTO"]},
]

var _options: Dictionary[StringName, Variant]
## For a net match, which has no bots yet.
var _hosting: bool
## key -> buttons, in the order of App.CHOICES[key].
var buttons: Dictionary[StringName, Array] = {}


func _init(options: Dictionary[StringName, Variant], hosting: bool = false) -> void:
	_options = options
	_hosting = hosting


func _build() -> void:
	add_heading("HOST A MATCH" if _hosting else "MATCH SETUP")
	add_gap(10)
	for spec: Dictionary in ROWS:
		if not (_hosting and spec.key == &"difficulty"):
			body.add_child(_option_row(spec))
	add_gap(20)
	var actions: HBoxContainer = MenuStyle.row(16)
	body.add_child(actions)
	add_button("BACK", &"back", actions, 180.0, &"back")
	var next: Button = add_button("CHOOSE CHARACTER", &"to_character", actions, 300.0)
	first_focus = next


func _option_row(spec: Dictionary) -> HBoxContainer:
	var line: HBoxContainer = MenuStyle.row(10)
	var title: Label = MenuStyle.label(spec.title, 18, HudStyle.DIM)
	title.custom_minimum_size.x = 150
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.add_child(title)
	var key: StringName = spec.key
	var values: Array = App.CHOICES[key]
	var group: ButtonGroup = ButtonGroup.new()
	buttons[key] = []
	for i: int in values.size():
		var value: Variant = values[i]
		var width: float = (4.0 * 120.0 + 3.0 * 10.0 - (values.size() - 1) * 10.0) / values.size()
		var node: Button = MenuStyle.button(spec.labels[i],
				func() -> void: option_chosen.emit(key, value), width)
		node.toggle_mode = true
		node.button_group = group
		node.button_pressed = _options[key] == value
		line.add_child(node)
		buttons[key].append(node)
	return line

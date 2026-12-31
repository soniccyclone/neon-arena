class_name SetupMenu
extends MenuScreen
## Match setup. To add an option: add its values to `App.CHOICES`, a default to `App.options`,
## a row here, and use it in `App._apply_config`. A row with `hosting` is only there for a net match.

const ROWS: Array[Dictionary] = [
	{"key": &"map", "title": "MAP", "labels": ["LIGHTHOUSE", "ROOFTOPS"]},
	{"key": &"kill_limit", "title": "KILL LIMIT", "labels": ["25", "50", "75", "100", "150"]},
	{"key": &"time_limit_min", "title": "TIME LIMIT", "labels": ["5 MIN", "10 MIN", "15 MIN", "20 MIN"]},
	{"key": &"bots", "title": "BOTS", "labels": ["ON", "OFF"], "hosting": true},
	{"key": &"difficulty", "title": "BOT SKILL", "labels": ["EASY", "NORMAL", "HARD"]},
	{"key": &"team", "title": "TEAM", "labels": ["CYAN", "AMBER", "AUTO"]},
]

var _options: Dictionary[StringName, Variant]
## For a net match.
var _hosting: bool
## For a net match: what others see.
var player_name: LineEdit
## key -> buttons, in the order of App.CHOICES[key].
var buttons: Dictionary[StringName, Array] = {}


func _init(options: Dictionary[StringName, Variant], hosting: bool = false) -> void:
	_options = options
	_hosting = hosting


func _build() -> void:
	add_heading("HOST A MATCH" if _hosting else "MATCH SETUP")
	add_gap(10)
	if _hosting:
		body.add_child(_name_row())
	for spec: Dictionary in ROWS:
		if _hosting or not spec.get("hosting", false):
			body.add_child(_option_row(spec))
	if _hosting:
		_set_skill_active(_options[&"bots"])
		buttons[&"bots"][0].pressed.connect(_set_skill_active.bind(true))
		buttons[&"bots"][1].pressed.connect(_set_skill_active.bind(false))
	add_gap(20)
	var actions: HBoxContainer = MenuStyle.row(16)
	body.add_child(actions)
	add_button("BACK", &"back", actions, 180.0, &"back")
	var next: Button = add_button("CHOOSE CHARACTER", &"to_character", actions, 300.0)
	first_focus = next


## Without bots their skill means nothing: greyed out, and the focus of keys and pad passes it by.
func _set_skill_active(active: bool) -> void:
	for node: Button in buttons[&"difficulty"]:
		node.disabled = not active
		node.focus_mode = Control.FOCUS_ALL if active else Control.FOCUS_NONE
	(buttons[&"difficulty"][0].get_parent() as Control).modulate.a = 1.0 if active else 0.4


## Kept with every key: whichever button comes next, it is not lost.
func _name_row() -> HBoxContainer:
	player_name = LineEdit.new()
	player_name.text = UserSettings.player_name
	player_name.placeholder_text = "Player"
	player_name.max_length = NetCodec.NAME_LENGTH
	player_name.custom_minimum_size = Vector2(510, 46)
	player_name.text_changed.connect(func(text: String) -> void: option_chosen.emit(&"player_name", text))
	var line: HBoxContainer = MenuStyle.row(10)
	line.add_child(_row_title("YOUR NAME"))
	line.add_child(player_name)
	return line


func _row_title(text: String) -> Label:
	var title: Label = MenuStyle.label(text, 18, HudStyle.DIM)
	title.custom_minimum_size.x = 150
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return title


func _option_row(spec: Dictionary) -> HBoxContainer:
	var line: HBoxContainer = MenuStyle.row(10)
	line.add_child(_row_title(spec.title))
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

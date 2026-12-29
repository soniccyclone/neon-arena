class_name SettingsMenu
extends MenuScreen
## Options, applied as they change and saved on leaving. Used from the main and pause menus.

const SLIDERS: Array[Dictionary] = [
	{"key": &"mouse_sensitivity", "title": "MOUSE SENSITIVITY", "min": 0.2, "max": 10.0, "step": 0.1, "format": "%.1f", "scale": 1.0},
	{"key": &"fov", "title": "FIELD OF VIEW (VERTICAL)", "min": 55.0, "max": 95.0, "step": 1.0, "format": "%.0f°", "scale": 1.0},
	{"key": &"master_volume", "title": "MASTER VOLUME", "min": 0.0, "max": 1.0, "step": 0.05, "format": "%.0f%%", "scale": 100.0},
	{"key": &"sfx_volume", "title": "EFFECTS VOLUME", "min": 0.0, "max": 1.0, "step": 0.05, "format": "%.0f%%", "scale": 100.0},
	{"key": &"music_volume", "title": "MUSIC VOLUME", "min": 0.0, "max": 1.0, "step": 0.05, "format": "%.0f%%", "scale": 100.0},
]
const TOGGLES: Array[Array] = [[&"invert_y", "INVERT Y"], [&"aim_toggle", "TOGGLE AIM"],
		[&"fullscreen", "FULLSCREEN (F11)"], [&"vsync", "VSYNC"],
		[&"developer_tools", "DEVELOPER TOOLS"]]

## Rows of the 3D view (`UserSettings.render_height`).
const RENDER_HEIGHTS: Array[Array] = [[480, "480P"], [720, "720P"], [0, "NATIVE"]]

var _over_game: bool
var _toggles: Dictionary[StringName, Button] = {}


func _init(over_game: bool = false) -> void:
	_over_game = over_game


func _add_background() -> void:
	if not _over_game:
		super()
		return
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(MenuStyle.BACKGROUND, 0.9)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)


func _build() -> void:
	body.add_theme_constant_override("separation", 10)
	add_heading("SETTINGS", 40)
	add_gap(4)
	for spec: Dictionary in SLIDERS:
		body.add_child(_slider_row(spec))
	for spec: Array in TOGGLES:
		body.add_child(_toggle_row(spec[0], spec[1]))
	body.add_child(_render_row())
	add_gap(6)
	add_button("BACK", &"back", null, 260.0, &"back")
	UserSettings.changed.connect(_refresh)


func _title(value: String) -> Label:
	var title: Label = MenuStyle.label(value, 18, HudStyle.DIM)
	title.custom_minimum_size.x = 260
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return title


func _slider_row(spec: Dictionary) -> HBoxContainer:
	var line: HBoxContainer = MenuStyle.row(16)
	line.add_child(_title(spec.title))
	var slider: HSlider = HSlider.new()
	slider.min_value = spec.min
	slider.max_value = spec.max
	slider.step = spec.step
	slider.value = UserSettings.get(spec.key)
	slider.custom_minimum_size = Vector2(300, 28)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(slider)
	var readout: Label = MenuStyle.label(spec.format % (slider.value * spec.scale), 18)
	readout.custom_minimum_size.x = 70
	line.add_child(readout)
	slider.value_changed.connect(func(value: float) -> void:
		UserSettings.set_value(spec.key, value)
		readout.text = spec.format % (value * spec.scale))
	if first_focus == null:
		first_focus = slider
	return line


func _toggle_row(key: StringName, title: String) -> HBoxContainer:
	var line: HBoxContainer = MenuStyle.row(16)
	line.add_child(_title(title))
	var toggle: Button = Button.new()
	toggle.toggle_mode = true
	toggle.custom_minimum_size = Vector2(386, 38)
	toggle.button_pressed = UserSettings.get(key)
	toggle.text = "ON" if toggle.button_pressed else "OFF"
	MenuStyle.add_sounds(toggle)
	toggle.toggled.connect(func(on: bool) -> void:
		toggle.text = "ON" if on else "OFF"
		UserSettings.set_value(key, on))
	line.add_child(toggle)
	_toggles[key] = toggle
	return line


func _render_row() -> HBoxContainer:
	var line: HBoxContainer = MenuStyle.row(16)
	line.add_child(_title("RENDER SCALE (3D VIEW)"))
	var group: ButtonGroup = ButtonGroup.new()
	for choice: Array in RENDER_HEIGHTS:
		var node: Button = MenuStyle.button(choice[1],
				func() -> void: UserSettings.set_value(&"render_height", choice[0]), 118.0)
		node.toggle_mode = true
		node.button_group = group
		node.button_pressed = UserSettings.render_height == choice[0]
		line.add_child(node)
	return line


## F11 can change fullscreen while the screen is open.
func _refresh() -> void:
	for key: StringName in _toggles:
		var on: bool = UserSettings.get(key)
		_toggles[key].set_pressed_no_signal(on)
		_toggles[key].text = "ON" if on else "OFF"

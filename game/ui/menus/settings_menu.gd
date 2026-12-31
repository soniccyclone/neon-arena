class_name SettingsMenu
extends MenuScreen
## Options in three tabs, applied as they change and saved on leaving. Used from the main and pause menus.

const TABS: Array[String] = ["GENERAL", "CONTROLLER", "CONTROLS"]

const SLIDERS: Array[Dictionary] = [
	{"key": &"mouse_sensitivity", "title": "MOUSE SENSITIVITY", "min": 0.2, "max": 10.0, "step": 0.1, "format": "%.1f", "scale": 1.0},
	{"key": &"fov", "title": "FIELD OF VIEW (VERTICAL)", "min": 55.0, "max": 95.0, "step": 1.0, "format": "%.0f°", "scale": 1.0},
	{"key": &"master_volume", "title": "MASTER VOLUME", "min": 0.0, "max": 1.0, "step": 0.05, "format": "%.0f%%", "scale": 100.0},
	{"key": &"sfx_volume", "title": "EFFECTS VOLUME", "min": 0.0, "max": 1.0, "step": 0.05, "format": "%.0f%%", "scale": 100.0},
	{"key": &"music_volume", "title": "MUSIC VOLUME", "min": 0.0, "max": 1.0, "step": 0.05, "format": "%.0f%%", "scale": 100.0},
]
const TOGGLES: Array[Array] = [[&"invert_y", "INVERT Y"], [&"aim_toggle", "TOGGLE AIM"],
		[&"fullscreen", "FULLSCREEN (F11)"], [&"vsync", "VSYNC"], [&"fps_counter", "FPS COUNTER"],
		[&"developer_tools", "DEVELOPER TOOLS"]]

const PAD_SLIDERS: Array[Dictionary] = [
	{"key": &"pad_look_x", "title": "TURN SPEED, LEFT AND RIGHT", "min": 40.0, "max": 500.0, "step": 10.0, "format": "%.0f°/S", "scale": 1.0},
	{"key": &"pad_look_y", "title": "TURN SPEED, UP AND DOWN", "min": 40.0, "max": 500.0, "step": 10.0, "format": "%.0f°/S", "scale": 1.0},
	{"key": &"pad_dead_zone", "title": "STICK DEAD ZONE", "min": 0.02, "max": 0.5, "step": 0.01, "format": "%.0f%%", "scale": 100.0},
	{"key": &"pad_curve", "title": "STICK CURVE (1 = EVEN)", "min": 1.0, "max": 3.0, "step": 0.1, "format": "%.1f", "scale": 1.0},
	{"key": &"pad_aim_assist", "title": "AIM ASSIST (0 = OFF)", "min": 0.0, "max": 0.8, "step": 0.05, "format": "%.0f%%", "scale": 100.0},
]
const PAD_TOGGLES: Array[Array] = [[&"pad_invert_y", "INVERT Y (STICK)"], [&"pad_sprint_toggle", "TOGGLE SPRINT"],
		[&"pad_vibration", "VIBRATION"], [&"pad_southpaw", "SWAP STICKS (SOUTHPAW)"]]

## Rows of the 3D view (`UserSettings.render_height`).
const RENDER_HEIGHTS: Array[Array] = [[480, "480P"], [720, "720P"], [0, "NATIVE"]]

## In the order of TABS.
var pages: Array[Control] = []
var _tabs: Array[Button] = []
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
	body.add_child(_tab_row())
	var general: VBoxContainer = _page(SLIDERS, TOGGLES, 6) # Tighter: it has the most rows and must fit 720.
	general.add_child(_render_row())
	pages = [general, _page(PAD_SLIDERS, PAD_TOGGLES), ControlsPage.new()]
	for page: Control in pages:
		body.add_child(page)
	show_tab(0)
	var actions: HBoxContainer = MenuStyle.row(16)
	body.add_child(actions)
	add_button("PERFORMANCE REPORT", &"perf", actions, 260.0)
	add_button("BACK", &"back", actions, 260.0, &"back")
	UserSettings.changed.connect(_refresh)


func show_tab(index: int) -> void:
	for i: int in pages.size():
		pages[i].visible = i == index
	# Up from the first row leads to the open tab, not to whichever lies above.
	var sliders: Array[Node] = pages[index].find_children("*", "HSlider", true, false)
	if pages[index] is ControlsPage:
		(pages[index] as ControlsPage).link_top(_tabs[index])
	if not sliders.is_empty():
		(sliders[0] as Control).focus_neighbor_top = (sliders[0] as Control).get_path_to(_tabs[index])


func _tab_row() -> HBoxContainer:
	var line: HBoxContainer = MenuStyle.row(12)
	var group: ButtonGroup = ButtonGroup.new()
	for i: int in TABS.size():
		var tab: Button = MenuStyle.button(TABS[i], show_tab.bind(i), 190.0)
		tab.custom_minimum_size.y = 40.0
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = i == 0
		line.add_child(tab)
		_tabs.append(tab)
	return line


func _page(sliders: Array[Dictionary], toggles: Array[Array], gap: int = 10) -> VBoxContainer:
	var page: VBoxContainer = MenuStyle.column(gap)
	for spec: Dictionary in sliders:
		page.add_child(_slider_row(spec))
	for spec: Array in toggles:
		page.add_child(_toggle_row(spec[0], spec[1]))
	return page


func _title(value: String) -> Label:
	var title: Label = MenuStyle.label(value, 18, HudStyle.DIM)
	title.custom_minimum_size.x = 280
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
	MenuStyle.add_focus_frame(slider)
	line.add_child(slider)
	var readout: Label = MenuStyle.label(spec.format % (slider.value * spec.scale), 18)
	readout.custom_minimum_size.x = 76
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
	toggle.custom_minimum_size = Vector2(392, 38)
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

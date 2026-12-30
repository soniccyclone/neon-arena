class_name MenuStyle
extends RefCounted
## Theme and widget factories shared by the menus: dark panels, thin neon edges, the HUD font.

const CYAN: Color = Color(0.1, 0.9, 1.0)
const AMBER: Color = Color(1.0, 0.58, 0.08)
const BACKGROUND: Color = Color(0.012, 0.018, 0.035)

static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = HudStyle.FONT
	_theme.default_font_size = 20
	var normal: StyleBoxFlat = box(Color(0.04, 0.08, 0.13, 0.92), Color(CYAN, 0.3), 1)
	var hover: StyleBoxFlat = box(Color(0.07, 0.16, 0.23, 0.96), CYAN, 1)
	var pressed: StyleBoxFlat = box(Color(0.06, 0.3, 0.38, 0.98), CYAN, 2)
	var focus: StyleBoxFlat = box(Color(0, 0, 0, 0), AMBER, 2)
	focus.draw_center = false
	focus.set_expand_margin_all(3.0)
	for type: String in ["Button", "CheckButton"]:
		_theme.set_stylebox("normal", type, normal)
		_theme.set_stylebox("hover", type, hover)
		_theme.set_stylebox("pressed", type, pressed)
		_theme.set_stylebox("hover_pressed", type, pressed)
		_theme.set_stylebox("disabled", type, box(Color(0.03, 0.05, 0.08, 0.8), Color(CYAN, 0.12), 1))
		_theme.set_stylebox("focus", type, focus)
		_theme.set_color("font_color", type, HudStyle.TEXT)
		_theme.set_color("font_hover_color", type, Color.WHITE)
		_theme.set_color("font_focus_color", type, Color.WHITE)
		_theme.set_color("font_pressed_color", type, Color.WHITE)
		_theme.set_color("font_hover_pressed_color", type, Color.WHITE)
		_theme.set_color("font_disabled_color", type, HudStyle.DIM)
	_theme.set_stylebox("normal", "LineEdit", normal)
	_theme.set_stylebox("focus", "LineEdit", focus)
	_theme.set_color("font_color", "LineEdit", Color.WHITE)
	_theme.set_color("font_placeholder_color", "LineEdit", HudStyle.DIM)
	_theme.set_color("font_color", "Label", HudStyle.TEXT)
	var track: StyleBoxFlat = box(Color(0.1, 0.16, 0.22), Color(CYAN, 0.25), 1)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	_theme.set_stylebox("slider", "HSlider", track)
	var filled: StyleBoxFlat = box(Color(CYAN, 0.7), CYAN, 0)
	_theme.set_stylebox("grabber_area", "HSlider", filled)
	_theme.set_stylebox("grabber_area_highlight", "HSlider", filled)
	_theme.set_stylebox("focus", "HSlider", focus)
	return _theme


static func box(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.border_width_bottom = width + 1 if width > 0 else 0
	style.corner_radius_top_left = 10
	style.corner_radius_bottom_right = 10
	style.corner_detail = 1
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


static func label(value: String, size: int = 20, color: Color = HudStyle.TEXT) -> Label:
	var node: Label = Label.new()
	node.text = value
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return node


## A button with menu sounds that calls `on_press`.
static func button(value: String, on_press: Callable, width: float = 300.0, sound: StringName = &"click") -> Button:
	var node: Button = Button.new()
	node.text = value
	node.custom_minimum_size = Vector2(width, 46)
	add_sounds(node, sound)
	node.pressed.connect(on_press)
	return node


static func add_sounds(node: BaseButton, sound: StringName = &"click") -> void:
	node.mouse_entered.connect(func() -> void: AudioHook.ui(&"hover"))
	node.focus_entered.connect(func() -> void: AudioHook.ui(&"hover"))
	node.pressed.connect(func() -> void: AudioHook.ui(sound))


## Sliders have no frame for the focus of their own.
static func add_focus_frame(node: Control) -> void:
	node.draw.connect(func() -> void:
		if node.has_focus():
			node.draw_style_box(node.get_theme_stylebox("focus"), Rect2(Vector2.ZERO, node.size)))
	node.focus_entered.connect(node.queue_redraw)
	node.focus_exited.connect(node.queue_redraw)


static func column(separation: int = 14) -> VBoxContainer:
	var node: VBoxContainer = VBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	node.alignment = BoxContainer.ALIGNMENT_CENTER
	return node


static func row(separation: int = 12) -> HBoxContainer:
	var node: HBoxContainer = HBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	node.alignment = BoxContainer.ALIGNMENT_CENTER
	return node

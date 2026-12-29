class_name DevStyle
extends RefCounted
## The look of the console and the developer menu: that of the other menus (`MenuStyle`), smaller and tighter.

const FONT_SIZE: int = 16
const ERROR: Color = Color(1.0, 0.45, 0.42)
const ECHO: Color = Color(0.45, 0.9, 1.0)

static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = MenuStyle.theme().duplicate() as Theme
	_theme.default_font_size = FONT_SIZE
	var normal: StyleBoxFlat = _tight(Color(0.04, 0.08, 0.13, 0.92), Color(MenuStyle.CYAN, 0.3), 1)
	var hover: StyleBoxFlat = _tight(Color(0.07, 0.16, 0.23, 0.96), MenuStyle.CYAN, 1)
	var pressed: StyleBoxFlat = _tight(Color(0.06, 0.34, 0.42, 0.98), MenuStyle.CYAN, 1)
	var focus: StyleBoxFlat = _tight(Color(0, 0, 0, 0), Color(MenuStyle.AMBER, 0.8), 1)
	focus.draw_center = false
	for type: String in ["Button", "OptionButton"]:
		_theme.set_stylebox("normal", type, normal)
		_theme.set_stylebox("hover", type, hover)
		_theme.set_stylebox("pressed", type, pressed)
		_theme.set_stylebox("hover_pressed", type, pressed)
		_theme.set_stylebox("disabled", type, _tight(Color(0.03, 0.05, 0.08, 0.8), Color(MenuStyle.CYAN, 0.12), 1))
		_theme.set_stylebox("focus", type, focus)
	for color: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		_theme.set_color(color, "OptionButton", HudStyle.TEXT)
	for type: String in ["LineEdit", "TextEdit"]:
		_theme.set_stylebox("normal", type, _tight(Color(0.01, 0.02, 0.04, 0.95), Color(MenuStyle.CYAN, 0.4), 1))
		_theme.set_stylebox("focus", type, focus)
		_theme.set_color("font_color", type, HudStyle.TEXT)
		_theme.set_color("font_placeholder_color", type, Color(HudStyle.DIM, 0.6))
		_theme.set_color("caret_color", type, MenuStyle.CYAN)
	_theme.set_stylebox("panel", "PopupMenu", _tight(Color(0.02, 0.05, 0.08, 0.99), MenuStyle.CYAN, 1))
	_theme.set_stylebox("hover", "PopupMenu", _tight(Color(0.06, 0.3, 0.38), MenuStyle.CYAN, 0))
	_theme.set_color("font_color", "PopupMenu", HudStyle.TEXT)
	_theme.set_stylebox("panel", "TooltipPanel", _tight(Color(0.02, 0.05, 0.08, 0.99), Color(MenuStyle.CYAN, 0.5), 1))
	_theme.set_font_size("font_size", "TooltipLabel", 15)
	_theme.set_color("default_color", "RichTextLabel", HudStyle.TEXT)
	_theme.set_color("selection_color", "RichTextLabel", Color(MenuStyle.CYAN, 0.35))
	_theme.set_font("normal_font", "RichTextLabel", HudStyle.FONT)
	_theme.set_font_size("normal_font_size", "RichTextLabel", FONT_SIZE)
	return _theme


static func panel() -> StyleBoxFlat:
	var style: StyleBoxFlat = MenuStyle.box(Color(0.015, 0.03, 0.05, 0.93), Color(MenuStyle.CYAN, 0.6), 1)
	style.set_content_margin_all(12.0)
	return style


static func _tight(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = MenuStyle.box(fill, edge, width)
	style.corner_radius_top_left = 5
	style.corner_radius_bottom_right = 5
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style

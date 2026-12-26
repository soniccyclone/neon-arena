class_name MenuScreen
extends Control
## Base of every full-screen menu: background, a centred column in `body`, and the signals the
## App listens to. Subclasses override `_build`.

signal action(name: StringName)
signal option_chosen(key: StringName, value: Variant)

var body: VBoxContainer = MenuStyle.column()
## Focused once the screen is in the tree, so the keyboard works immediately.
var first_focus: Control


func _ready() -> void:
	theme = MenuStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_add_background()
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	center.add_child(body)
	_build()
	_focus_first.call_deferred()


## Deferred, so a screen replaced in the same frame does not try to take focus.
func _focus_first() -> void:
	if first_focus != null and is_inside_tree():
		first_focus.grab_focus()


func _add_background() -> void:
	add_child(Backdrop.new())


func _build() -> void:
	pass


## An action button in `parent` (default: the column).
func add_button(value: String, name_of_action: StringName, parent: Node = null, width: float = 300.0,
		sound: StringName = &"click") -> Button:
	var node: Button = MenuStyle.button(value, func() -> void: action.emit(name_of_action), width, sound)
	node.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	(parent if parent != null else body).add_child(node)
	if first_focus == null:
		first_focus = node
	return node


func add_heading(value: String, size: int = 44) -> void:
	body.add_child(MenuStyle.label(value, size))
	var rule: ColorRect = ColorRect.new()
	rule.color = Color(MenuStyle.CYAN, 0.8)
	rule.custom_minimum_size = Vector2(220, 2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(rule)


func add_gap(height: float) -> void:
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = height
	body.add_child(gap)

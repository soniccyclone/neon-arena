class_name MenuScreen
extends Control
## Base of every full-screen menu: background, a centred column in `body`, and the signals the
## App listens to. Subclasses override `_build`.

signal action(name: StringName)
signal option_chosen(key: StringName, value: Variant)

var body: VBoxContainer = MenuStyle.column()
## Focused once the screen is in the tree, so keyboard and gamepad work immediately. The frame around it shows only if the pad was
## used last, or once the focus is moved.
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
	_link_rows()
	_focus_first.call_deferred()
	InputDevice.changed.connect(_on_device_changed)


## Left and right stay within a row. Left to itself Godot takes the nearest edge, which may be in the row above.
func _link_rows() -> void:
	for row: Node in body.find_children("*", "HBoxContainer", true, false):
		var line: Array[Node] = row.get_children().filter(func(node: Node) -> bool: return node is BaseButton or node is Slider)
		for i: int in line.size():
			var control: Control = line[i]
			control.focus_neighbor_left = control.get_path_to(line[maxi(i - 1, 0)])
			control.focus_neighbor_right = control.get_path_to(line[mini(i + 1, line.size() - 1)])


## Deferred, so a screen replaced in the same frame does not try to take focus.
func _focus_first() -> void:
	if first_focus != null and is_inside_tree():
		first_focus.grab_focus(not InputDevice.using_pad)


func _on_device_changed() -> void:
	if InputDevice.using_pad:
		_show_focus.call_deferred() # After the event that made the change, which may move the focus itself.
	else:
		_show_focus() # Before it: a key that moves the focus shows it again.


func _show_focus() -> void:
	if not is_inside_tree():
		return
	var owner_now: Control = get_viewport().gui_get_focus_owner()
	if owner_now == null or not is_ancestor_of(owner_now):
		if InputDevice.using_pad:
			_focus_first()
	elif owner_now.has_focus(true) != InputDevice.using_pad:
		owner_now.grab_focus(not InputDevice.using_pad)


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

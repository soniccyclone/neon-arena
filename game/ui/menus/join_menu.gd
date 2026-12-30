class_name JoinMenu
extends SetupMenu
## Where to find the host of a net match, and which team to ask for.

var address: LineEdit
var _notice: String


func _init(options: Dictionary[StringName, Variant], notice: String = "") -> void:
	super(options)
	_notice = notice


func _build() -> void:
	add_heading("JOIN A MATCH")
	body.add_child(MenuStyle.label("The host sees the address on the screen and in the pause menu", 18, HudStyle.DIM))
	if not _notice.is_empty():
		body.add_child(MenuStyle.label(_notice, 20, MenuStyle.AMBER))
	add_gap(10)
	address = LineEdit.new()
	address.text = UserSettings.join_address
	address.placeholder_text = "192.168.1.20"
	address.alignment = HORIZONTAL_ALIGNMENT_CENTER
	address.max_length = 80
	address.custom_minimum_size = Vector2(360, 46)
	address.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	address.text_submitted.connect(func(_text: String) -> void: _go_on())
	body.add_child(address)
	body.add_child(_option_row(ROWS[ROWS.find_custom(func(row: Dictionary) -> bool: return row.key == &"team")]))
	add_gap(20)
	var actions: HBoxContainer = MenuStyle.row(16)
	body.add_child(actions)
	add_button("BACK", &"back", actions, 180.0, &"back")
	var next: Button = MenuStyle.button("CHOOSE CHARACTER", _go_on)
	actions.add_child(next)
	first_focus = address if address.text.is_empty() else next


func _go_on() -> void:
	if address.text.strip_edges().is_empty():
		address.grab_focus()
		return
	option_chosen.emit(&"address", address.text.strip_edges())
	action.emit(&"to_character")

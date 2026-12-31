class_name DisconnectedScreen
extends MenuScreen
## A net match has ended for us without our doing: the host has left, or the line was cut.

var _reason: String


func _init(reason: String) -> void:
	_reason = reason


func _build() -> void:
	add_heading("DISCONNECTED", 56)
	add_gap(6)
	body.add_child(MenuStyle.label(_reason, 24, MenuStyle.AMBER))
	add_gap(18)
	first_focus = add_button("MAIN MENU", &"menu")
	add_button("JOIN AGAIN", &"rejoin")

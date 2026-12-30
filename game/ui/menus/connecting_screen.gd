class_name ConnectingScreen
extends MenuScreen
## Until the host answers.

var _address: String
var _heading: String


func _init(address: String, heading: String = "CONNECTING") -> void:
	_address = address
	_heading = heading


func _build() -> void:
	add_heading(_heading, 56)
	body.add_child(MenuStyle.label(_address, 20, HudStyle.DIM))
	add_gap(18)
	add_button("CANCEL", &"back", null, 300.0, &"back")

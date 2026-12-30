class_name PauseMenu
extends MenuScreen
## Over the frozen match. A net match goes on behind it, for everybody.

## With an entry for the developer menu.
var _dev_tools: bool


func _init(dev_tools: bool = false) -> void:
	_dev_tools = dev_tools


func _add_background() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(MenuStyle.BACKGROUND, 0.93)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)


func _build() -> void:
	add_heading("MENU" if Net.is_active() else "PAUSED", 48)
	if Net.is_active():
		body.add_child(MenuStyle.label("The match goes on", 18, HudStyle.DIM))
	if Net.is_host():
		body.add_child(MenuStyle.label("Friends join at   %s" % NetSession.get_address_text(), 20, MenuStyle.AMBER))
	add_gap(18)
	add_button("RESUME", &"resume")
	add_button("SETTINGS", &"settings")
	if _dev_tools:
		add_button("DEVELOPER MENU", &"dev_menu")
	if not Net.is_active() or Net.is_host():
		add_button("RESTART MATCH", &"restart")
	add_button("PERFORMANCE REPORT", &"perf")
	add_button("QUIT TO MENU", &"menu", null, 300.0, &"back")

class_name PauseMenu
extends MenuScreen
## Over the frozen match.


func _add_background() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(MenuStyle.BACKGROUND, 0.93)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)


func _build() -> void:
	add_heading("PAUSED", 48)
	add_gap(18)
	add_button("RESUME", &"resume")
	add_button("SETTINGS", &"settings")
	add_button("RESTART MATCH", &"restart")
	add_button("QUIT TO MENU", &"menu", null, 300.0, &"back")

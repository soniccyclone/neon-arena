class_name MainMenu
extends MenuScreen
## Title screen.

## Why the player is back here, if it was not their wish.
var _notice: String


func _init(notice: String = "") -> void:
	_notice = notice


func _build() -> void:
	var title: Label = MenuStyle.label("NEON ARENA", 96)
	title.add_theme_color_override("font_shadow_color", Color(MenuStyle.CYAN, 0.35))
	title.add_theme_constant_override("shadow_outline_size", 18)
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 0)
	body.add_child(title)
	body.add_child(MenuStyle.label("8 v 8  TEAM DEATHMATCH", 20, MenuStyle.AMBER))
	body.add_child(MenuStyle.label(PerfHardware.get_version(), 15, HudStyle.DIM)) # The dev build ends in `.dev`.
	add_gap(34)
	if not _notice.is_empty():
		body.add_child(MenuStyle.label(_notice, 22, MenuStyle.AMBER))
	add_button("PLAY", &"play")
	if Net.is_available():
		var line: HBoxContainer = MenuStyle.row(12)
		body.add_child(line)
		add_button("HOST", &"host", line, 144.0)
		add_button("JOIN", &"join", line, 144.0)
	if DevTools.is_enabled():
		add_button("SANDBOX", &"sandbox")
	add_button("SETTINGS", &"settings")
	add_button("QUIT", &"quit", null, 300.0, &"back")

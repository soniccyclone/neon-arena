class_name MainMenu
extends MenuScreen
## Title screen.


func _build() -> void:
	var title: Label = MenuStyle.label("NEON ARENA", 96)
	title.add_theme_color_override("font_shadow_color", Color(MenuStyle.CYAN, 0.35))
	title.add_theme_constant_override("shadow_outline_size", 18)
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 0)
	body.add_child(title)
	body.add_child(MenuStyle.label("8 v 8  TEAM DEATHMATCH", 20, MenuStyle.AMBER))
	add_gap(34)
	add_button("PLAY", &"play")
	if DevTools.is_enabled():
		add_button("SANDBOX", &"sandbox")
	add_button("SETTINGS", &"settings")
	if not OS.has_feature("web"):  # a browser tab cannot be quit from inside
		add_button("QUIT", &"quit", null, 300.0, &"back")

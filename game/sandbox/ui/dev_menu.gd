class_name DevMenu
extends PanelContainer
## The mouse-driven side of the developer console, down the left of the screen. Its tabs are DevPanels; whatever they do goes through
## `DevConsole.execute` and so shows up in the console, ready to be copied into a recipe.

signal close_requested()

const WIDTH: float = 596.0
const MARGIN: float = 14.0
const REFRESH_SEC: float = 0.25
## Tab -> its panel. The names are the sections of the commands.
const PANELS: Dictionary[String, GDScript] = {
	"player": preload("res://game/sandbox/ui/player_panel.gd"),
	"bots": preload("res://game/sandbox/ui/bots_panel.gd"),
	"pickups": preload("res://game/sandbox/ui/pickups_panel.gd"),
	"world": preload("res://game/sandbox/ui/world_panel.gd"),
	"recipes": preload("res://game/sandbox/ui/recipes_panel.gd"),
}
## Works without cheats.
const FREE_TAB: String = "recipes"

var console: DevConsole
var tab: String = "player"
## By name. Made when the menu is opened for the first time.
var panels: Dictionary[String, DevPanel] = {}
var status: Label

var _tabs: Dictionary[String, Button] = {}
var _scroll: ScrollContainer = ScrollContainer.new()
var _cheats: VBoxContainer = VBoxContainer.new()
var _since_refresh: float = 0.0


func _init(of: DevConsole) -> void:
	console = of
	console.executed.connect(_on_executed)


func _ready() -> void:
	theme = DevStyle.theme()
	add_theme_stylebox_override("panel", DevStyle.panel())
	anchor_bottom = 1.0
	offset_left = MARGIN
	offset_top = MARGIN
	offset_right = MARGIN + WIDTH
	offset_bottom = -MARGIN


func set_open(open: bool) -> void:
	visible = open
	set_process(open)
	if open:
		if panels.is_empty():
			_build()
		show_tab(tab)


func show_tab(which: String) -> void:
	if not panels.has(which):
		return
	tab = which
	for key: String in panels:
		_tabs[key].set_pressed_no_signal(key == which)
	_scroll.scroll_vertical = 0
	refresh()


func get_panel(which: String) -> DevPanel:
	return panels[which]


func refresh() -> void:
	_since_refresh = 0.0
	var allowed: bool = console.may_cheat()
	for key: String in panels:
		panels[key].visible = key == tab and (allowed or key == FREE_TAB)
	_cheats.visible = not allowed and tab != FREE_TAB
	if panels[tab].visible and console.session != null:
		panels[tab].refresh()


func _process(delta: float) -> void:
	_since_refresh += delta / maxf(Engine.time_scale, 0.001)
	if _since_refresh >= REFRESH_SEC:
		refresh()


func _build() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var top: HBoxContainer = HBoxContainer.new()
	column.add_child(top)
	var title: Label = MenuStyle.label("DEVELOPER MENU", 20)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close: Button = Button.new()
	close.text = "CLOSE"
	MenuStyle.add_sounds(close, &"back")
	close.pressed.connect(close_requested.emit)
	top.add_child(close)
	var tabs: HBoxContainer = HBoxContainer.new()
	column.add_child(tabs)
	for key: String in PANELS:
		var button: Button = Button.new()
		button.text = key.to_upper()
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MenuStyle.add_sounds(button)
		button.pressed.connect(show_tab.bind(key))
		tabs.add_child(button)
		_tabs[key] = button
	_build_cheats(column)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	var pages: MarginContainer = MarginContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages.add_theme_constant_override("margin_right", 8)
	_scroll.add_child(pages)
	for key: String in PANELS:
		panels[key] = PANELS[key].new(console, key)
		pages.add_child(panels[key])
	status = MenuStyle.label("Beside this menu, hold the right mouse button to turn the view.", 14, HudStyle.DIM)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	status.clip_text = true
	column.add_child(status)


func _build_cheats(column: Control) -> void:
	var text: Label = MenuStyle.label("Cheats are off in this match.", 16)
	_cheats.add_child(text)
	var allow: Button = Button.new()
	allow.text = "ALLOW THEM UNTIL IT ENDS"
	allow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	MenuStyle.add_sounds(allow)
	allow.pressed.connect(func() -> void:
		console.execute("cheats 1")
		refresh())
	_cheats.add_child(allow)
	column.add_child(_cheats)


## The last line and what came of it; the console has the rest.
func _on_executed(line: String, result: DevConsole.Result) -> void:
	if status == null:
		return
	_since_refresh = REFRESH_SEC # Show the effect with the next frame.
	status.text = "%s%s   %s" % [ConsoleScreen.PROMPT, line, result.text.substr(result.done.length()).get_slice("\n", 0)]
	status.tooltip_text = result.text
	status.add_theme_color_override("font_color", HudStyle.DIM if result.ok else DevStyle.ERROR)

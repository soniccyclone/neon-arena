class_name DevUi
extends CanvasLayer
## Everything the developer tools put on the screen over the game: the console and the developer menu, one at a time. A child of the
## DevConsole, so it exists only while the developer tools are on. Both leave the middle of the screen free and the game running.

const CONSOLE: StringName = &"console"
const MENU: StringName = &"menu"

var console: DevConsole
var console_screen: ConsoleScreen
var menu: DevMenu
## CONSOLE, MENU or "".
var shown: StringName = &""

## Catches clicks beside the panels, which would otherwise take the mouse for the game.
var _back: Control = Control.new()
var _hint: Label
var _ran_args: bool = false


func _init(of: DevConsole) -> void:
	console = of
	name = "DevUi"
	layer = 20 # Above the menus.
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -12


func _ready() -> void:
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back.mouse_force_pass_scroll_events = false
	_back.gui_input.connect(_on_back_input)
	add_child(_back)
	console_screen = ConsoleScreen.new(console)
	add_child(console_screen)
	menu = DevMenu.new(console)
	menu.close_requested.connect(close)
	add_child(menu)
	_hint = MenuStyle.label("CLICK TO TAKE THE MOUSE", 18)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.offset_top = -170.0
	_hint.offset_bottom = -140.0
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("font", HudStyle.FONT)
	add_child(_hint)
	_hint.visible = false
	_show_panels()


func _exit_tree() -> void:
	shown = &""
	_release_player()


func is_open() -> bool:
	return shown != &""


func open(which: StringName) -> void:
	shown = which
	_show_panels()
	MouseCapture.set_captured(false)
	_hold_player()


func close() -> void:
	if not is_open():
		return
	shown = &""
	_show_panels()
	_release_player()
	if console.app == null:
		return
	# A browser only locks the mouse after a click or a key, and Escape is not one of those.
	if not (OS.has_feature("web") and Input.is_physical_key_pressed(KEY_ESCAPE)):
		console.app.take_mouse()
	wait_for_click()


func toggle(which: StringName) -> void:
	if shown == which:
		close()
	else:
		open(which)


## In a browser: says that a click is needed, until the game has the mouse.
func wait_for_click() -> void:
	set_process(OS.has_feature("web"))


func on_screen_changed() -> void:
	if shown == MENU and not console.app.screen in [&"match", &"pause", &"loading"]:
		close()


## Scripted runs, after `--`: `--exec="give sniper; show speed"` runs console lines and `--dev-ui=console|player|bots|...` opens the
## console, or the menu on that tab.
func on_session_started() -> void:
	_make_room()
	wait_for_click()
	if _ran_args or not CmdArgs.is_automated():
		return
	_ran_args = true
	if CmdArgs.extra.has("exec"):
		console.execute(CmdArgs.extra["exec"])
	var panel: String = CmdArgs.extra.get("dev-ui", "")
	if not panel.is_empty():
		open(CONSOLE if panel == "console" else MENU)
		if shown == MENU:
			menu.show_tab(panel)


## Before the GUI, so that the key which opens the console is never typed into it.
func _input(event: InputEvent) -> void:
	if event.is_action(&"dev_console"): # Also while it is held, and when it is let go.
		if event.is_action_pressed(&"dev_console"):
			toggle(CONSOLE)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"dev_menu") and not _is_typing() and _can_open_menu():
		if console.app.screen == &"pause":
			console.app.do_action(&"dev_menu")
		else:
			toggle(MENU)
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif is_open() and _is_pad(event):
		# These screens are for keyboard and mouse. All a pad can do is leave them: B (above) or Start.
		if event.is_action_pressed(&"pause"):
			close()
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed(&"scoreboard"):
		Input.action_release(&"scoreboard") # Tab has work to do here; the scoreboard stays away.


func _physics_process(_delta: float) -> void:
	_hold_player() # A new match may have begun meanwhile.


func _process(_delta: float) -> void:
	var app: App = console.app
	_hint.visible = app != null and app.screen == &"match" and not is_open() and not MouseCapture.is_captured() \
			and not InputDevice.using_pad
	if MouseCapture.is_captured():
		set_process(false)


## Triggers pass: `InputDevice` has to see them being let go.
func _is_pad(event: InputEvent) -> bool:
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	return event is InputEventJoypadButton or (motion != null and not PadLayout.TRIGGERS.values().has(motion.axis))


func _is_typing() -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func _can_open_menu() -> bool:
	return shown == MENU or (console.session != null and console.app != null and console.app.screen in [&"match", &"pause"])


func _show_panels() -> void:
	_back.visible = is_open()
	console_screen.set_open(shown == CONSOLE)
	menu.set_open(shown == MENU)
	_hint.visible = false
	set_process(false)
	set_physics_process(is_open())
	_make_room()


## The notes of the recipe stay beside the menu.
func _make_room() -> void:
	var sandbox: SandboxSession = console.session as SandboxSession
	if sandbox != null and sandbox.tools != null:
		sandbox.tools.notice.left_edge = DevMenu.MARGIN + DevMenu.WIDTH if shown == MENU else 0.0


func _hold_player() -> void:
	if console.session != null and console.session.controller != null:
		InputHold.hold(console.session.controller, &"dev_ui")


func _release_player() -> void:
	if console.session != null and is_instance_valid(console.session.controller):
		InputHold.release(console.session.controller, &"dev_ui")


## Beside the menu, the view turns while the right mouse button is held: for whatever is to be put at the crosshair.
func _on_back_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if shown != MENU or motion == null or not motion.button_mask & MOUSE_BUTTON_MASK_RIGHT or not console.may_cheat():
		return
	var tools: SandboxTools = SandboxTools.of(console.session)
	if tools.freecam.active:
		tools.freecam.look(motion.screen_relative)
	elif not tools.clock.frozen:
		console.session.controller.look(motion.screen_relative)

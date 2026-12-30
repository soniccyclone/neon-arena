extends SandboxTestBase
## What the developer tools put on the screen: console, developer menu, overlays, free camera, recipe notes. Keys and mouse go through
## `Input.parse_input_event`, the way they come from a person.

const DUMMY: Dictionary = {"player": {"at": "lane_0"}, "bots": [{"name": "Dummy 1", "at": "lane_10", "god": true, "directives": {"dummy": true}}]}

var _lines: PackedStringArray = []


func _key(code: Key, down: bool, letter: String = "", echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.unicode = letter.unicode_at(0) if down and not letter.is_empty() else 0
	event.pressed = down
	event.echo = echo
	Input.parse_input_event(event)


func _tap(code: Key, letter: String = "") -> void:
	_key(code, true, letter)
	await _frames()
	_key(code, false)
	await _frames()


func _type(text: String) -> void:
	for letter: String in text:
		await _tap(OS.find_keycode_from_string(letter.to_upper()) if letter != " " else KEY_SPACE, letter)


func _frames(count: int = 2) -> void:
	for i: int in count:
		await get_tree().process_frame
		await get_tree().physics_frame


func _click(at: Vector2, index: MouseButton) -> void:
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = index
		event.pressed = down
		event.position = get_tree().root.get_final_transform() * at
		event.global_position = event.position
		Input.parse_input_event(event)
		await _frames()


func _move_mouse(counts: Vector2, buttons: int = 0) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.relative = counts
	event.screen_relative = counts
	event.position = get_tree().root.get_final_transform() * Vector2(1000, 400)
	event.global_position = event.position
	event.button_mask = buttons
	Input.parse_input_event(event)
	await _frames()


func _ui() -> DevUi:
	return app.dev_ui


func _tools() -> SandboxTools:
	return (app.session as SandboxSession).tools


## Records every console line from now on.
func _listen() -> void:
	_lines.clear()
	app.console.executed.connect(func(line: String, _r: DevConsole.Result) -> void: _lines.append(line))


func _find_button(root: Node, text: String) -> Button:
	for node: Node in root.find_children("*", "Button", true, false):
		if (node as Button).text == text and not node.is_queued_for_deletion():
			return node
	return null


## Presses a button of a tab and expects one console line.
func _press(tab: String, text: String, line: String) -> void:
	_ui().menu.show_tab(tab)
	var button: Button = _find_button(_ui().menu.get_panel(tab), text)
	check(button != null, "%s has a button %s" % [tab, text])
	if button == null:
		return
	_lines.clear()
	if button.toggle_mode:
		button.button_pressed = not button.button_pressed
	else:
		button.pressed.emit()
	check(_lines == PackedStringArray([line]), "%s > %s runs `%s`, got %s" % [tab, text, line, _lines])


# --- Off ----------------------------------------------------------------------------------------

func test_off_there_is_nothing_and_the_keys_do_nothing() -> void:
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.001
	await _ticks(4)
	# Everybody stands still: a fight brings tracers, puffs, sounds and dropped weapons into the tree and takes them out again.
	app.session._set_brains_enabled(false)
	await _ticks(30)
	var before: int = get_tree().get_node_count()
	await _tap(KEY_QUOTELEFT, "`")
	await _tap(KEY_G, "g")
	check(app.dev_ui == null and app.console == null, "no screens")
	for type: String in ["DevUi", "DevConsole", "DevMenu", "ConsoleScreen", "InputHold", "SandboxTools", "SandboxOverlays", "SandboxFreecam", "SandboxNotice"]:
		check(app.find_children("*", type, true, false).is_empty(), "no " + type)
	check(get_tree().get_node_count() == before and app.session.controller.input_enabled and MouseCapture.is_captured(),
			"the match goes on as it was, %d nodes and now %d" % [before, get_tree().get_node_count()])
	app.pause()
	check(_find_button(app, "DEVELOPER MENU") == null, "no entry in the pause menu")
	await _close()


func test_new_keys_are_free_and_near() -> void:
	for action: StringName in [&"dev_console", &"dev_menu"]:
		var mine: InputEventKey = InputMap.action_get_events(action)[0]
		for other: StringName in InputMap.get_actions():
			if other != action and not String(other).begins_with("ui_"):
				check(not InputMap.action_has_event(other, mine), "%s does not share its key with %s" % [action, other])
	check(InputDevice.get_key_name(&"dev_console") == "`" and InputDevice.get_key_name(&"dev_menu") == "G", "backquote and G")


# --- Console ------------------------------------------------------------------------------------

func test_console_opens_runs_a_line_and_closes() -> void:
	await _open({"player": {"at": "lane_0"}})
	var controller: PlayerController = app.session.controller
	check(MouseCapture.is_captured() and controller.input_enabled and not _ui().is_open(), "playing")
	_key(KEY_QUOTELEFT, true, "`")
	await _frames()
	_key(KEY_QUOTELEFT, true, "`", true)
	await _frames()
	_key(KEY_QUOTELEFT, false)
	await _frames()
	var screen: ConsoleScreen = _ui().console_screen
	check(_ui().shown == DevUi.CONSOLE and screen.is_visible_in_tree(), "open, and holding the key does not close it")
	check(screen.input.text.is_empty(), "the key is not typed: \"%s\"" % screen.input.text)
	check(not MouseCapture.is_captured() and not controller.input_enabled and not get_tree().paused, "mouse free, player off, game running")
	check(screen.get_global_rect().end.y < screen.get_viewport_rect().size.y * 0.5 - 20.0, "the crosshair stays in view")
	await _type("give sniper")
	check(screen.input.text == "give sniper", "typed: \"%s\"" % screen.input.text)
	await _tap(KEY_ENTER)
	check(app.session.player.weapons.current.def.id == &"sniper", "it ran")
	check(screen.get_text().contains("] give sniper\ngot the sniper"), "both in the scrollback: %s" % screen.get_text())
	check(screen.input.text.is_empty() and screen.input.has_focus() and screen.input.is_editing(), "ready for the next line")
	await _type("fly")
	await _tap(KEY_ENTER)
	check(screen.get_text().contains("unknown command \"fly\""), "errors too")
	_good("clear")
	check(screen.get_text().is_empty(), "clear")
	await _tap(KEY_QUOTELEFT, "`")
	check(not _ui().is_open() and MouseCapture.is_captured() and controller.input_enabled, "closed, playing again")
	check(controller.find_children("*", "InputHold", true, false).is_empty(), "nothing holds the player")
	await _tap(KEY_QUOTELEFT, "`")
	await _tap(KEY_ESCAPE)
	check(not _ui().is_open() and app.screen == &"match" and not get_tree().paused, "Escape closes it, without the pause menu")
	await _close()


func test_player_gets_no_input_while_the_console_is_open() -> void:
	var tools: SandboxTools = await _open({"player": {"at": "lane_0"}})
	var me: Character = tools.player
	_ui().open(DevUi.CONSOLE)
	await _frames()
	_key(KEY_W, true, "w")
	_key(KEY_V, true, "v")
	await _ticks(20)
	await _move_mouse(Vector2(300, 0))
	check(_flat(me.global_position, Vector3.ZERO) < 0.05 and not me.dodging and me.yaw == 0.0, "stands still: %s" % me.global_position)
	check(_ui().console_screen.input.text == "wv", "the keys are typed")
	_key(KEY_V, false)
	_ui().close()
	await _ticks(20)
	check(_flat(me.global_position, Vector3.ZERO) > 0.5, "a held key counts again at once")
	_key(KEY_W, false)
	await _move_mouse(Vector2(300, 0))
	check(me.yaw != 0.0 or app.session.controller.get_view().x != 0.0, "and the mouse turns the view")
	await _close()


func test_console_history_and_completion() -> void:
	await _open(DUMMY)
	_ui().open(DevUi.CONSOLE)
	var screen: ConsoleScreen = _ui().console_screen
	await _frames()
	for line: String in ["god 1", "ammo", "ammo", "reset"]:
		screen.submit(line)
	check(screen.history == PackedStringArray(["god 1", "ammo", "reset"]), "a repeated line counts once: %s" % screen.history)
	await _type("he")
	var shown: PackedStringArray = []
	for key: Key in [KEY_UP, KEY_UP, KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_DOWN]:
		await _tap(key)
		shown.append(screen.input.text)
	check(shown == PackedStringArray(["reset", "ammo", "god 1", "god 1", "ammo", "reset", "he"]), "up and down, and back to the draft: %s" % shown)
	screen.input.clear()
	await _type("recipe l")
	screen.input.text = "recipe_l"
	screen.input.caret_column = 8
	await _tap(KEY_TAB)
	check(screen.input.text == "recipe_l" and screen.get_text().contains("recipe_list   recipe_load"), "lists what it could be")
	check(screen.input.has_focus(), "Tab stays in the line")
	for pair: Array in [["he", "he"], ["hea", "health "], ["gi", "give "], ["give s", "give s"], ["give sn", "give sniper "], ["god; tp la", "god; tp lane_"],
			["bot_kick d", "bot_kick \"Dummy 1\" "], ["bot_kick \"Dummy ", "bot_kick \"Dummy 1\" "], ["bot_do all jump_", "bot_do all jump_every="], ["xyz", "xyz"]]:
		check(app.console.complete_line(pair[0]) == pair[1], "`%s` becomes `%s`: `%s`" % [pair[0], pair[1], app.console.complete_line(pair[0])])
	_good(app.console.complete_line("bot_kick d"))
	check(_tools().bots.get_all().is_empty(), "a completed name with a space works")
	await _close()


func test_console_survives_a_change_of_scene() -> void:
	UserSettings.developer_tools = true
	await _open_app()
	await _tap(KEY_G, "g")
	check(not _ui().is_open(), "no developer menu without a game")
	await _tap(KEY_QUOTELEFT, "`")
	check(_ui().shown == DevUi.CONSOLE, "the console opens in the main menu")
	_ui().console_screen.submit("recipe_load katana_roll")
	await _frames(5)
	check(app.session is SandboxSession and _tools().recipe.id == "katana_roll", "the sandbox started below it")
	check(_ui().is_open() and not MouseCapture.is_captured() and not app.session.controller.input_enabled, "the console is still open, the player off")
	_ui().close()
	check(MouseCapture.is_captured() and app.session.controller.input_enabled, "now it is played")
	await _close()


func test_console_and_the_countdown_of_a_match() -> void:
	UserSettings.developer_tools = true
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.1
	var controller: PlayerController = app.session.controller
	_ui().open(DevUi.CONSOLE)
	await _ticks(20)
	check(Game.state == Game.MatchState.PLAYING and not controller.input_enabled, "the match began, the player is still off")
	_key(KEY_TAB, true)
	await _frames()
	check(not (app.session.find_children("*", "Scoreboard", true, false)[0] as Control).visible, "Tab completes, the scoreboard stays away")
	_key(KEY_TAB, false)
	await _frames()
	app.on_focus_lost()
	check(app.screen == &"match", "another window does not pause it")
	_ui().close()
	check(controller.input_enabled and not controller.look_while_disabled, "on now")
	app.end_session()
	app.start_match()
	app.session.warmup_left = 5.0
	controller = app.session.controller
	_ui().open(DevUi.CONSOLE)
	_ui().close()
	check(not controller.input_enabled and controller.look_while_disabled, "closed during the countdown: looking about only")
	app.session.warmup_left = 0.001
	await _ticks(3)
	_ui().open(DevUi.CONSOLE)
	Game.end_match()
	await _frames()
	_ui().close()
	check(not controller.input_enabled and app.screen == &"results" and not MouseCapture.is_captured(), "a match that ended stays ended")
	await _close()


# --- Developer menu -----------------------------------------------------------------------------

func test_menu_opens_by_key_and_from_the_pause_menu() -> void:
	await _open(DUMMY)
	await _tap(KEY_G, "g")
	check(_ui().shown == DevUi.MENU and not MouseCapture.is_captured() and not app.session.controller.input_enabled and not get_tree().paused, "open")
	var rect: Rect2 = _ui().menu.get_global_rect()
	var view: Vector2 = _ui().menu.get_viewport_rect().size
	check(rect.end.x < view.x * 0.5 - 5.0 and rect.end.y <= view.y, "beside the crosshair, all on the screen: %s of %s" % [rect, view])
	_ui().menu.show_tab("recipes")
	var id: LineEdit = _ui().menu.get_panel("recipes").find_children("*", "LineEdit", true, false)[0]
	id.grab_focus()
	id.edit()
	await _type("bug")
	check(id.text == "bug" and _ui().shown == DevUi.MENU, "a G in a text field is a G")
	id.release_focus()
	await _tap(KEY_G, "g")
	check(not _ui().is_open() and MouseCapture.is_captured() and app.session.controller.input_enabled, "closed")
	app.pause()
	check(_find_button(app, "DEVELOPER MENU") != null, "in the pause menu")
	app.do_action(&"dev_menu")
	await _frames()
	check(app.screen == &"match" and _ui().shown == DevUi.MENU and not MouseCapture.is_captured() and not get_tree().paused, "opens over the running game")
	await _tap(KEY_QUOTELEFT, "`")
	check(_ui().shown == DevUi.CONSOLE and not _ui().menu.visible, "one at a time")
	_ui().open(DevUi.MENU)
	app.do_action(&"menu")
	check(not _ui().is_open() if _ui() != null else true, "gone with the game")
	await _close()


func test_menu_works_with_the_mouse() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	await _tap(KEY_G, "g")
	var button: Button = _find_button(_ui().menu.get_panel("player"), "SNIPER")
	await _click(button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	check(tools.player.weapons.current.def.id == &"sniper", "a click on a button")
	await _ticks(60)
	await _click(Vector2(1000, 400), MOUSE_BUTTON_LEFT)
	await _click(Vector2(1000, 400), MOUSE_BUTTON_WHEEL_DOWN)
	check(tools.player.weapons.current.magazine == 4 and not MouseCapture.is_captured() and not app.session.controller.selector.is_open, "beside it a click does nothing to the game")
	await _move_mouse(Vector2(200, 0))
	check(tools.player.yaw == 0.0, "nor does the mouse")
	await _move_mouse(Vector2(200, 0), MOUSE_BUTTON_MASK_RIGHT)
	check(tools.player.yaw < -0.05, "but it turns the view with the right button held: %.2f" % tools.player.yaw)
	await _close()


func test_player_tab() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	_ui().open(DevUi.MENU)
	_listen()
	_press("player", "SNIPER", "give sniper")
	check(tools.player.weapons.current.def.id == &"sniper", "and it happens")
	check(_ui().console_screen.get_text().contains("] give sniper\n"), "and is to be read in the console")
	check(_ui().menu.status.text.contains("got the sniper"), "and at the bottom of the menu")
	_press("player", "REFILL AMMO", "ammo")
	_press("player", "50", "health 50")
	_press("player", "GOD", "god 1")
	_press("player", "GOD", "god 0")
	_press("player", "ENDLESS AMMO", "infinite_ammo 1")
	_press("player", "ENDLESS STAMINA", "infinite_stamina 1")
	_press("player", "TO CROSSHAIR", "tp crosshair")
	_press("player", "BACK TO START", "reset")
	var place: WordChoice = _ui().menu.get_panel("player").find_children("*", "WordChoice", true, false)[0]
	place.choose("lane_25")
	_press("player", "GO THERE", "tp lane_25")
	check(_flat(tools.player.global_position, Vector3(0, 0, -25)) < 0.1, "at the marker")
	_press("player", "NOCLIP", "noclip 1")
	_good("noclip 0")
	_ui().menu.refresh()
	check(not _find_button(_ui().menu.get_panel("player"), "NOCLIP").button_pressed, "shows what the console switched")
	await _close()


func test_bots_tab() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	_ui().open(DevUi.MENU)
	_listen()
	var panel: BotsPanel = _ui().menu.get_panel("bots")
	_ui().menu.show_tab("bots")
	var add: Array[Node] = panel.find_children("*", "WordChoice", true, false)
	(add[0] as WordChoice).choose("cyan")
	(add[1] as WordChoice).choose("pistol")
	(add[2] as WordChoice).choose("hard")
	(add[3] as WordChoice).choose("female")
	(add[4] as WordChoice).choose("lane_25")
	_press("bots", "ADD BOT", "bot_add cyan pistol hard female at lane_25")
	_press("bots", "ADD DUMMY", "bot_dummy lane_25")
	check(tools.bots.get_all().size() == 3, "three bots")
	_ui().menu.refresh()
	check(_find_button(panel, "bot1") != null and _find_button(panel, "dummy1") != null, "listed")
	_find_button(panel, "Dummy 1").pressed.emit()
	check(panel.who.get_word() == "Dummy 1", "chosen by its row")
	var dummy: Character = tools.bots.find("Dummy 1")
	for step_of: Array in [["move", "strafe", "bot_do \"Dummy 1\" move=strafe"], ["crouch", "1", "bot_do \"Dummy 1\" crouch=1"], ["crouch", "", "bot_do \"Dummy 1\" crouch=off"],
			["move", "walk", "bot_do \"Dummy 1\" move=walk walk_to=crosshair"], ["walk_to", "lane_5", "bot_do \"Dummy 1\" walk_to=lane_5"]]:
		_lines.clear()
		(panel.orders[step_of[0]] as WordChoice).choose(step_of[1])
		check(_lines == PackedStringArray([step_of[2]]), "%s: %s" % [step_of[2], _lines])
	_lines.clear()
	(panel.orders["strafe_width"] as LineEdit).text_submitted.emit("3")
	check(_lines == PackedStringArray(["bot_do \"Dummy 1\" strafe_width=3"]), "a number: %s" % _lines)
	check(tools.bots.get_directives(dummy) == {"dummy": true, "move": "walk", "walk_to": "lane_5", "strafe_width": 3.0}, "all of it arrived: %s" % tools.bots.get_directives(dummy))
	check(panel.orders.size() == SandboxDirectives.TYPES.size(), "a control for every order there is")
	panel.who.choose("all")
	_press("bots", "ATTACK ME", "bot_do all clear attack=player")
	_press("bots", "DUMMY", "bot_do all clear dummy")
	check(panel.get_node(".") != null and tools.bots.get_all().all(func(c: Character) -> bool: return tools.bots.get_directives(c) == {"dummy": true}), "for all")
	_press("bots", "NO DAMAGE", "bot_god all")
	_press("bots", "NO ORDERS", "bot_do all clear")
	_ui().menu.refresh()
	_press("bots", "REMOVE", "bot_kick \"Dummy 1\"")
	_press("bots", "REMOVE ALL", "bot_kick all")
	check(tools.bots.get_all().is_empty(), "gone")
	_ui().menu.refresh()
	await _close()


func test_pickups_and_world_tabs() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	_ui().open(DevUi.MENU)
	_listen()
	var choices: Array[Node] = _ui().menu.get_panel("pickups").find_children("*", "WordChoice", true, false)
	(choices[0] as WordChoice).choose("sniper")
	(choices[1] as WordChoice).choose("lane_5")
	_press("pickups", "ONCE", "pickup sniper lane_5")
	_press("pickups", "AS A PAD", "pad sniper 10 lane_5")
	check(WeaponPickup.all.size() == 2, "both there")
	_press("pickups", "REMOVE ALL WEAPONS ON THE GROUND", "pickup_clear")
	_press("world", "x 0.5", "timescale 0.5")
	check(Engine.time_scale == 0.5, "slow")
	var slider: HSlider = _ui().menu.get_panel("world").find_children("*", "HSlider", true, false)[0]
	_ui().menu.refresh()
	check(slider.value == 0.5, "the slider follows")
	_lines.clear()
	slider.value = 1.0
	check(_lines == PackedStringArray(["timescale 1.0"]) and Engine.time_scale == 1.0, "slider: %s" % _lines)
	_press("world", "PAUSE", "pause 1")
	_press("world", "STEP 8", "step 8")
	_press("world", "PAUSE", "pause 0")
	_press("world", "FREE CAMERA", "freecam 1")
	_press("world", "FREE CAMERA", "freecam 0")
	for overlay: String in ConsoleCommands.OVERLAY_WORDS:
		_press("world", overlay.to_upper(), "show %s 1" % overlay)
		check(tools.is_overlay_on(ConsoleCommands.OVERLAY_WORDS[overlay]), overlay + " is on")
	_press("world", "RESET DAMAGE COUNT", "damage_reset")
	_press("world", "1.5 s", "respawn_delay 1.5")
	_lines.clear()
	(_ui().menu.get_panel("world").find_children("*", "WordChoice", true, false)[0] as WordChoice).choose("start")
	check(_lines == PackedStringArray(["respawn_at start"]) and tools.respawn_at == "start", "respawn: %s" % _lines)
	await _close()


func test_recipes_tab() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("katana_roll"))
	_ui().open(DevUi.MENU)
	_listen()
	_ui().menu.show_tab("recipes")
	var panel: DevPanel = _ui().menu.get_panel("recipes")
	for id: String in SandboxRecipe.list_ids():
		check(panel.find_child(id, true, false) != null, "lists " + id)
	_press("recipes", "SHOW NOTES", "notes 0")
	check(tools.notice.get_text().is_empty(), "notes hidden")
	_press("recipes", "SHOW NOTES", "notes 1")
	check(tools.notice.get_text().contains("Katana out of a roll"), "and back")
	_press("recipes", "START OVER", "recipe_load katana_roll")
	_lines.clear()
	(panel.find_child("stamina", true, false) as Button).pressed.emit()
	check(_lines == PackedStringArray(["recipe_load stamina"]) and tools.recipe.id == "stamina", "loads: %s" % _lines)
	_press("recipes", "ARENA", "map arena")
	_press("recipes", "SANDBOX", "map sandbox")
	_press("recipes", "START OVER", "map sandbox")
	var fields: Array[Node] = panel.find_children("*", "LineEdit", true, false)
	(fields[0] as LineEdit).text = "zz_ui_test"
	(fields[1] as LineEdit).text = "My \"own\" test"
	(panel.find_children("*", "TextEdit", true, false)[0] as TextEdit).text = "Do this.\n\nThat; happens."
	_press("recipes", "SAVE", "recipe_save zz_ui_test \"My 'own' test\" \"Do this.\" \"That; happens.\"")
	var saved: SandboxRecipe = SandboxRecipe.load_id("zz_ui_test")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("res://sandbox/recipes/zz_ui_test.json"))
	check(saved.errors.is_empty() and saved.get_title() == "My 'own' test" and saved.get_notes() == PackedStringArray(["Do this.", "That; happens."]), "saved and read again: %s" % saved.data)
	check(not SandboxRecipe.list_ids().has("zz_ui_test"), "the test cleaned up")
	await _close()


func test_menu_finds_new_commands_by_itself() -> void:
	await _open()
	var heard: Array = []
	app.console.section = "world"
	app.console.add("weather", [DevCommand.Arg.new("kind", func() -> PackedStringArray: return ["sun", "rain"]), DevCommand.Arg.new("[strength:float]")],
			"a command of tomorrow", ConsoleCommands.CHEAT, func(args: Array) -> String:
				heard.append(args)
				return "")
	var wet: Array[bool] = [false]
	app.console.add_variable("wet", "bool", "a switch of tomorrow", ConsoleCommands.CHEAT, func() -> bool: return wet[0], func(on: bool) -> void: wet[0] = on)
	_ui().open(DevUi.MENU)
	_listen()
	_press("world", "WET", "wet 1")
	check(wet[0], "a variable becomes a switch")
	_press("world", "RUN", "weather sun")
	check(heard == [["sun"]], "arguments become fields: %s" % [heard])
	# Every command that belongs to a tab is on it, by hand or by itself.
	for command: DevCommand in app.console.commands.values():
		if not command.section.is_empty():
			var panel: DevPanel = _ui().menu.get_panel(command.section)
			var shown: bool = panel.laid_out.has(command.name)
			check(shown, "%s is on the tab %s" % [command.name, command.section])
	await _close()


func test_menu_asks_for_cheats_in_a_match() -> void:
	UserSettings.developer_tools = true
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.001
	await _ticks(4)
	_ui().open(DevUi.MENU)
	for tab: String in DevMenu.PANELS:
		_ui().menu.show_tab(tab)
		check(_ui().menu.get_panel(tab).visible == (tab == "recipes"), "without cheats: " + tab)
	check(app.session.find_children("*", "SandboxTools", true, false).is_empty(), "looking changes nothing")
	_ui().menu.show_tab("player")
	_listen()
	_find_button(_ui().menu, "ALLOW THEM UNTIL IT ENDS").pressed.emit()
	check(_lines == PackedStringArray(["cheats 1"]) and _ui().menu.get_panel("player").visible, "allowed")
	_press("player", "GOD", "god 1")
	check(app.session.player.invulnerable, "and they work")
	await _close()


# --- Overlays -----------------------------------------------------------------------------------

func _overlay(flag: StringName) -> Node:
	var overlays: SandboxOverlays = _tools().find_children("*", "SandboxOverlays", true, false)[0]
	return overlays.active.get(flag)


func test_overlays_come_and_go() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	var overlays: SandboxOverlays = tools.find_children("*", "SandboxOverlays", true, false)[0]
	check(overlays.active.is_empty() and overlays.get_child_count() == 0, "off: nothing there")
	for word: String in ConsoleCommands.OVERLAY_WORDS:
		_good("show %s 1" % word)
	await _frames()
	check(overlays.active.size() == ConsoleCommands.OVERLAY_WORDS.size(), "all on")
	for word: String in ConsoleCommands.OVERLAY_WORDS:
		var node: Node = _overlay(ConsoleCommands.OVERLAY_WORDS[word])
		_good("show %s 0" % word)
		await _frames()
		check(not is_instance_valid(node), "%s is gone" % word)
	check(overlays.active.is_empty(), "all off")
	await _close()


func test_roles_overlay() -> void:
	var tools: SandboxTools = await _open({"map": "arena", "player": {"at": "spawn_t0_01"}, "bots": [{"name": "Scout", "at": "spawn_t1_01", "weapon": "sniper"}]})
	_good("show roles 1")
	for i: int in 60:
		await _frames()
	var overlay: Node3D = _overlay(&"show_roles")
	var bot: Character = tools.bots.find("Scout")
	check(overlay.labels.size() == 1 and overlay.labels.has(bot), "a label for the bot, none for the player")
	check(overlay.labels[bot].text.begins_with("MID"), "it says the role: " + overlay.labels[bot].text)
	check(overlay.points.has(&"vantage_01"), "and the vantage points have theirs")
	var brain: BotBrain = bot.get_children().filter(func(n: Node) -> bool: return n is BotBrain)[0]
	brain.world.vantages.claim(1, bot.team, brain.id)
	overlay._refresh()
	check(overlay.points[&"vantage_02"].text.contains("Scout") and overlay.labels[bot].text.contains("vantage_02"), "with who has them")
	_good("show roles 0")
	await _close()


func test_hitbox_overlay_fits_the_shapes() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	_good("show hitboxes 1; bot_do all crouch")
	await _frames(8)
	var dummy: Character = tools.bots.get_all()[0]
	var outlines: Dictionary = _overlay(&"show_hitboxes").outlines
	check(outlines.size() == 2, "one for each character")
	var head: MeshInstance3D = outlines[dummy][0]
	var body: MeshInstance3D = outlines[dummy][1]
	check(head.visible and body.visible and not (outlines[tools.player][0] as Node3D).visible, "not around the player's own eyes")
	check(head.global_position.distance_to(dummy.head_hitbox.global_position) < 0.02 and absf(head.global_basis.get_scale().x - 0.17) < 0.001, "head: %s" % head.global_transform)
	check(body.global_position.distance_to(dummy.body_hitbox.global_position) < 0.02 and absf(body.global_basis.get_scale().y - (dummy.get_hull_height() - 0.3)) < 0.01, "body, crouched")
	check((head.material_override as StandardMaterial3D).albedo_color != (body.material_override as StandardMaterial3D).albedo_color, "told apart")
	_good("freecam 1")
	await _frames()
	check((outlines[tools.player][0] as Node3D).visible, "the free camera shows the player's too")
	_good("bot_kick all")
	await _frames()
	check(outlines.size() == 1, "a removed bot takes its outline along")
	await _close()


func test_reach_overlay() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	_good("show reach 1; give pistol")
	await _frames()
	var overlay: Node3D = _overlay(&"show_reach")
	check(not overlay.reach.visible and not overlay.wave.visible, "nothing for a gun")
	_good("give katana")
	await _frames()
	check(overlay.reach.visible and not overlay.wave.visible, "the katana has a reach")
	check_near(-overlay.reach.mesh.get_aabb().position.z, WeaponDef.find(&"katana").melee_range, 0.05, "as far as it cuts")
	_good("give hammer")
	await _frames()
	check(overlay.reach.visible and overlay.wave.visible, "the hammer has both")
	check_near(overlay.wave.mesh.get_aabb().size.x * 0.5, 7.5, 0.05, "radius of the shockwave")
	app.session.controller.spectate = true
	await _ticks(64)
	tools.player.intent.fire_pressed = true
	await _ticks(30)
	check(overlay.last.visible, "the last shockwave shows")
	check(_flat(overlay.last.global_position, tools.log.last_shockwave["centre"]) < 0.01, "where it was")
	await _ticks(64 * 3 + 10)
	check(not overlay.last.visible, "for a moment")
	await _close()


func test_damage_overlay_counts_and_keeps_the_middle_free() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	var dummy: Character = tools.bots.get_all()[0]
	var view: Vector2 = get_viewport().get_visible_rect().size
	_good("show damage 1; give pistol")
	var overlay: Control = _overlay(&"show_damage_numbers")
	check(overlay.get_readout(dummy).is_empty(), "nothing before the first hit")
	await _ticks(40)
	app.session.controller.spectate = true
	tools.player.intent.look_at_point(tools.player.get_eye_position(), dummy.get_head_position())
	await _ticks(2)
	tools.player.intent.fire_pressed = true
	await _ticks(2)
	check(overlay.numbers.size() == 1 and overlay.numbers[0]["text"] == "60 H" and overlay.numbers[0]["headshot"], "a headshot: %s" % [overlay.numbers])
	check((overlay.numbers[0]["at"] as Vector3).distance_to(dummy.get_head_position()) < 0.25, "at the point it hit")
	dummy.take_damage(24.0, tools.player, &"pistol")
	check(overlay.get_readout(dummy) == "LAST 24    TOTAL 84    HITS 2", "over the dummy: %s" % overlay.get_readout(dummy))
	var middle: Rect2 = Rect2(view * 0.5 - Vector2.ONE * 30.0, Vector2.ONE * 60.0)
	for x: int in range(-200, 201, 20):
		for y: int in range(-120, 121, 20):
			var point: Vector2 = view * 0.5 + Vector2(x, y)
			check(not overlay.get_number_rect(overlay.numbers[0], point).intersects(middle), "a number at %s stays off the crosshair" % point)
			check(not overlay.get_readout_rect(point, "LAST 24    TOTAL 84    HITS 2").intersects(middle), "a readout at %s stays off the crosshair" % point)
	_good("damage_reset")
	check(overlay.numbers.is_empty() and overlay.get_readout(dummy).is_empty(), "reset")
	dummy.take_damage(24.0, tools.player, &"pistol")
	await _ticks(90)
	check(overlay.numbers.is_empty(), "numbers fade")
	await _close()


func test_speed_and_distance_overlays() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	_good("show speed 1; show distance 1")
	await _frames()
	var speed: Control = _overlay(&"show_speed")
	var distance: Control = _overlay(&"show_distance")
	check(speed.text == "0.0 m/s    UP +0.0    STAMINA 100", speed.text)
	check(distance.text.begins_with("9.") and distance.text.contains("Dummy 1"), "the dummy: " + distance.text)
	_key(KEY_W, true)
	_key(KEY_SHIFT, true)
	await _ticks(50)
	check(speed.text.to_float() > 8.0 and not speed.text.contains("STAMINA 100"), "a sprint: " + speed.text)
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	var view: Vector2 = speed.size
	check(speed.get_text_rect().position.y > view.y * 0.75, "at the bottom")
	check(not distance.get_text_rect().intersects(Rect2(view * 0.5 - Vector2.ONE * 34.0, Vector2.ONE * 68.0)), "beside the crosshair")
	app.session.controller.set_view(Vector2(0, 1.0))
	await _frames()
	check(distance.text.is_empty(), "the sky has no distance")
	check(tools.player.alive, "")
	await _close()


# --- Free camera --------------------------------------------------------------------------------

func test_freecam_looks_and_flies_in_a_frozen_game() -> void:
	var tools: SandboxTools = await _open(DUMMY)
	var controller: PlayerController = app.session.controller
	_good("show distance 1; pause 1; freecam 1")
	var camera: SandboxFreecam = tools.freecam
	check(get_tree().paused and get_viewport().get_camera_3d() == camera and not controller.input_enabled, "it has the view")
	check(camera.global_position.distance_to(tools.player.get_eye_position()) < 0.05, "starts at the eye")
	var began: float = Game.time_elapsed
	await _move_mouse(Vector2(400, 200))
	check(camera.global_basis.get_euler().y < -0.05 and camera.global_basis.get_euler().x < -0.02, "looks around: %s" % camera.global_basis.get_euler())
	_key(KEY_W, true)
	_key(KEY_SPACE, true)
	await get_tree().create_timer(0.4).timeout
	_key(KEY_W, false)
	_key(KEY_SPACE, false)
	await _frames()
	check(camera.global_position.z < -0.5 and camera.global_position.y > 2.2, "flies: %s" % camera.global_position)
	check(Game.time_elapsed == began and _flat(tools.player.global_position, Vector3.ZERO) < 0.05 and tools.player.yaw == 0.0, "the game stood still")
	check(not (_overlay(&"show_distance").text as String).is_empty(), "the ray works while frozen")
	var at: Vector3 = camera.global_position
	_ui().open(DevUi.CONSOLE)
	await _frames()
	_key(KEY_W, true, "w")
	await _frames(6)
	_key(KEY_W, false)
	check(camera.global_position == at, "typing does not move it")
	_ui().close()
	check(camera.active and not controller.input_enabled, "closing the console leaves it on")
	_good("bot_dummy crosshair")
	var expected: Vector3 = (tools.find_place("crosshair") as Transform3D).origin
	check(_flat(tools.bots.find("dummy1").global_position, expected) < 0.1, "the crosshair is that of the camera")
	_good("freecam 0; pause 0")
	# Freezing brings the free camera by itself, and takes it away again; one switched on by hand stays.
	_good("pause 1")
	check(camera.active, "pause switches the free camera on")
	_good("pause 0")
	check(not camera.active, "and off again when the game goes on")
	_good("freecam 1; pause 1; pause 0")
	check(camera.active, "a free camera switched on by hand stays")
	_good("freecam 0")
	check(get_viewport().get_camera_3d() == controller.camera and controller.input_enabled and not controller.third_person, "back in the player's eyes")
	_good("freecam 1")
	_good("recipe_load stamina")
	check(not camera.active and controller.input_enabled, "a recipe ends it")
	await _close()


# --- Notes and recipes --------------------------------------------------------------------------

func test_notes_hide_and_return() -> void:
	var tools: SandboxTools = await _open()
	check(tools.notice.get_text().contains("test") or tools.notice.get_text().is_empty(), "")
	for id: String in SandboxRecipe.list_ids():
		tools = await _open_recipe(SandboxRecipe.load_id(id))
		await _frames()
		check(tools.notice.shown and tools.notice.get_rect().end.y < get_viewport().get_visible_rect().size.y * 0.5 - 30.0, "%s: the notes end above the crosshair: %s" % [id, tools.notice.get_rect()])
	await _tap(KEY_TAB)
	check(not tools.notice.shown, "Tab hides them")
	await _tap(KEY_TAB)
	check(tools.notice.shown, "and shows them again")
	tools.notice._process(100.0)
	check(tools.notice.shown, "until Tab")
	await _tap(KEY_TAB)
	_good("notes 1")
	check(tools.notice.shown, "the command too")
	tools.notice.display("T", ["n"])
	tools.notice._process(100.0)
	check(not tools.notice.shown, "a new recipe's go by themselves")
	await _close()


func test_vault_recipe_bot_jumps_the_wall() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("vault_cover"))
	var bot: Character = tools.bots.find("Jumper")
	var crossings: int = 0
	var side: float = 1.0
	for i: int in 64 * 20:
		await get_tree().physics_frame
		if absf(bot.global_position.z + 8.0) > 1.5 and signf(bot.global_position.z + 8.0) != side:
			side = -side
			crossings += 1
	check(crossings >= 8, "back and forth over it: %d times in 20 s" % crossings)
	await _close()


func test_recipe_can_start_frozen_in_a_proper_pose() -> void:
	var tools: SandboxTools = await _open({"bots": [{"name": "D", "at": "lane_5", "directives": {"dummy": true}}], "world": {"paused": true}})
	await _ticks(20)
	var before: float = Game.time_elapsed
	await _ticks(5)
	check(get_tree().paused and tools.clock.frozen and Game.time_elapsed == before, "frozen")
	check_near(before / DT, SandboxTools.SETTLE_TICKS, 0.01, "after a moment to settle")
	await _close()

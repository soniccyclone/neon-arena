extends SandboxTestBase
## Choosing a map: the match setup, the app's options and the sandbox console.


func test_the_choice_reaches_the_match() -> void:
	check(MapList.DEFAULT == &"arena" and MatchConfig.new().map == &"arena", "the lighthouse unless told otherwise")
	for map: StringName in MapList.SCENES:
		check(map in App.CHOICES[&"map"] and ResourceLoader.exists(MapList.SCENES[map]), "%s can be chosen" % map)
	check(MapList.get_path_of(&"nowhere") == MapList.SCENES[MapList.DEFAULT], "an unknown name is the default")
	await _open_app()
	check(app.options[&"map"] == &"arena", "nothing chosen yet")
	app.show_setup()
	var menu: SetupMenu = app.find_children("*", "SetupMenu", true, false)[0] as SetupMenu
	(menu.buttons[&"map"][1] as Button).pressed.emit()
	check(app.options[&"map"] == &"rooftops", "chosen in the menu")
	app.start_match()
	await _ticks(3)
	check(Game.config.map == &"rooftops" and app.session.level is Rooftops, "the match is on the rooftops")
	await _close()


func test_the_console_changes_maps() -> void:
	var tools: SandboxTools = await _open()
	_good("map rooftops")
	await _ticks(3)
	tools = (app.session as SandboxSession).tools
	check(app.session.level is Rooftops, "there")
	check(tools.find_place("spot_crane_jib") != null and tools.find_place("start") != null, "its places have names")
	_good("map arena")
	await _ticks(3)
	check(app.session.level is Arena, "and away")
	await _close()

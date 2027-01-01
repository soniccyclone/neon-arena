class_name App
extends Node
## Main scene and screen router. Menus emit actions; every button ends up in `do_action`.
## Owns at most one MatchSession.

## `--join` without an address: how long to look for a match on the local network.
const FIND_SEC: float = 4.0

const CHOICES: Dictionary[StringName, Array] = {
	&"kill_limit": [25, 50, 75, 100, 150],
	&"time_limit_min": [5, 10, 15, 20],
	&"difficulty": [MatchConfig.Difficulty.EASY, MatchConfig.Difficulty.NORMAL, MatchConfig.Difficulty.HARD],
	&"team": [0, 1, -1],
	&"bots": [true, false],
	&"map": [&"arena", &"rooftops"],
}

## What the menus have chosen. team -1 = auto. bots: of a net match that we host; kept in `UserSettings.host_bots`.
var options: Dictionary[StringName, Variant] = {
	&"kill_limit": 50, &"time_limit_min": 10, &"difficulty": MatchConfig.Difficulty.NORMAL,
	&"team": -1, &"avatar": &"male", &"map": MapList.DEFAULT, &"bots": true}
## What the menus lead to: a match alone (""), or a net match as its &"host" or to &"join" one.
var net_role: StringName = &""
## main, setup, join, settings, character, connecting, disconnected, loading, match, pause, pause_settings, results
var screen: StringName = &""
var session: MatchSession
## The command layer of the developer tools. Null while they are off.
var console: DevConsole
## Its screen and the developer menu. Comes and goes with `console`.
var dev_ui: DevUi
## Measures a match when something asks for it (`wants_perf`); `PerfReport` makes the report.
var perf: PerfRecorder = PerfRecorder.new()
## Endings of what was saved beside the last report (`PerfReport.COMPANIONS`).
var perf_files: PackedStringArray = []
## While it runs, every match is one of its stretches.
var perf_tour: PerfTour

var _ui: CanvasLayer = CanvasLayer.new()
var _menu: Control
var _team: int = 0
## A sandbox is running or being loaded: the console is there even with the option off.
var _in_sandbox: bool = false
## Where the performance report was opened from.
var _perf_from: StringName = &""
## Looking at the report during a match has it measured to its end.
var _measure_this_match: bool = false
## A match is being played: not over yet, nor its results on the screen.
var _in_match: bool = false
var _match_began: int = 0
var _overlay: PerfOverlay
## Client: the match that the host has called us into.
var _welcome: NetCodec.Welcome
## The address used last to join.
var _joined: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("C++ part: ", Native.describe())
	_ui.layer = 10
	add_child(_ui)
	_read_args()
	_add_perf()
	UserSettings.changed.connect(_update_console)
	UserSettings.changed.connect(update_perf)
	InputDevice.pad_lost.connect(on_focus_lost)
	Net.welcomed.connect(_on_welcomed)
	Net.closed.connect(_on_net_closed)
	var recipe: Variant = DevTools.get_requested_recipe()
	var shot: String = CmdArgs.extra.get("menu-shot", "")
	if not shot.is_empty():
		_show_for_screenshot(StringName(shot))
	elif recipe != null:
		launch_sandbox(SandboxRecipe.load_id(recipe))
	elif CmdArgs.extra.has("perf-tour"):
		_tour_and_quit()
	elif CmdArgs.extra.has("host") or CmdArgs.extra.has("join"):
		net_role = &"host" if CmdArgs.extra.has("host") else &"join"
		launch_match()
	elif CmdArgs.is_perf_run():
		launch_match()
	elif CmdArgs.autotest:
		start_match()
	else:
		show_main()


func _exit_tree() -> void:
	end_session()
	Net.close()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if _is_back(event):
		do_action(&"back")
		get_viewport().set_input_as_handled()


## Esc goes back everywhere. On a pad B does in the menus but crouches in a match, and Start only pauses and resumes.
func _is_back(event: InputEvent) -> bool:
	if not event is InputEventJoypadButton:
		return event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel")
	if event.is_action_pressed(&"pause"):
		return screen in [&"match", &"pause"]
	# A crouch pressed as the last kill falls must not leave the results.
	return event.is_action_pressed(&"ui_cancel") and screen != &"match" and not (_menu is ResultsScreen and not (_menu as ResultsScreen).armed)


func _notification(what: int) -> void:
	# Both, because not every desktop reports the application-wide one.
	if (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT) \
			and not CmdArgs.is_automated() and DisplayServer.get_name() != "headless":
		on_focus_lost()


# --- Actions ------------------------------------------------------------------------------------

## The single handler behind every button (and Esc, which is `back`).
func do_action(action: StringName) -> void:
	match action:
		&"play", &"change_setup":
			net_role = &""
			show_setup()
		&"host":
			net_role = &"host"
			show_setup()
		&"join":
			net_role = &"join"
			show_join()
		&"settings": show_settings(screen == &"pause")
		&"quit": get_tree().quit()
		&"to_character": show_character_select()
		&"deploy": launch_match()
		&"resume": resume()
		&"restart", &"rematch":
			if session is SandboxSession:
				launch_sandbox((session as SandboxSession).get_fresh_recipe())
			else:
				launch_match()
		&"sandbox" when DevTools.is_enabled(): launch_sandbox(SandboxRecipe.empty())
		&"dev_menu" when dev_ui != null:
			dev_ui.open(DevUi.MENU)
			resume()
		&"perf": show_perf()
		&"menu": show_main()
		&"rejoin": _rejoin()
		&"back": _back()
		_: push_warning("App: unknown action %s" % action)


func set_option(key: StringName, value: Variant) -> void:
	if key == &"address":
		UserSettings.set_value(&"join_address", value)
		UserSettings.save_settings()
		return
	if key == &"player_name": # Saved when it is used, not with every letter.
		UserSettings.set_value(&"player_name", NetCodec.clean_name(value))
		return
	options[key] = value
	if key == &"bots":
		UserSettings.set_value(&"host_bots", value)
		UserSettings.save_settings()


func _back() -> void:
	match screen:
		&"setup": show_main()
		&"settings":
			UserSettings.save_settings()
			show_main()
		&"join": show_main()
		&"connecting": show_join()
		&"disconnected": show_main()
		&"character" when net_role == &"join": show_join()
		&"character": show_setup()
		&"match": pause()
		&"pause": resume()
		&"pause_settings":
			UserSettings.save_settings()
			_show_pause_menu()
		&"perf" when _perf_from == &"results": _show_results(Game.get_leading_team(), session)
		&"perf" when _perf_from == &"pause": _show_pause_menu()
		&"perf": show_settings(_perf_from == &"pause_settings")
		&"results" when Net.is_active(): show_main()
		&"results": show_setup()


# --- Screens ------------------------------------------------------------------------------------

## `notice` tells why, if the player did not ask for it.
func show_main(notice: String = "") -> void:
	_leave_for_menu()
	_show(&"main", MainMenu.new(notice))


func show_setup() -> void:
	_leave_for_menu()
	_show(&"setup", SetupMenu.new(options, net_role == &"host"))


func show_join(notice: String = "") -> void:
	_leave_for_menu()
	_show(&"join", JoinMenu.new(options, notice))


func _leave_for_menu() -> void:
	end_session()
	Net.close()
	_in_sandbox = false
	AudioHook.music(&"menu")


func show_character_select() -> void:
	_team = options[&"team"] if options[&"team"] >= 0 else randi() % 2
	_show(&"character", CharacterSelect.new(options, _team, net_role == &"join"))


func show_settings(from_pause: bool = false) -> void:
	_show(&"pause_settings" if from_pause else &"settings", SettingsMenu.new(from_pause))


func show_perf() -> void:
	var over_game: bool = session != null
	_perf_from = screen
	var report: PerfReport = save_perf_report() if perf.has_data() else null
	var idle: bool = not perf.recording
	if _in_match:
		_measure_this_match = true
		update_perf()
	_show(&"perf", PerfScreen.new(report, over_game, idle and perf.recording))


## Loading screen, then a fresh match with the current options. Also used for rematch and restart. To join one we have to ask first;
## then only the host starts matches.
func launch_match() -> void:
	if net_role != &"join":
		_launch(start_match)
	elif not Net.is_active():
		_connect()


## The same for the sandbox. A recipe with errors opens the empty map and shows them.
func launch_sandbox(recipe: SandboxRecipe) -> void:
	Net.close()
	net_role = &""
	_in_sandbox = true
	_launch(start_sandbox.bind(recipe))


func _launch(start: Callable) -> void:
	if screen == &"loading":
		return
	end_session()
	if wants_perf():
		perf.mark_loading()
	_show(&"loading", LoadingScreen.new())
	await get_tree().process_frame
	await get_tree().process_frame
	if is_inside_tree() and screen == &"loading":
		start.call()


## Builds the session at once, without the loading screen.
func start_match() -> void:
	end_session()
	_in_sandbox = false
	if net_role == &"host" and not Net.is_active():
		_introduce_ourselves()
		var error: String = Net.host(CmdArgs.extra.get("port", str(Net.DEFAULT_PORT)).to_int())
		if not error.is_empty():
			show_main(error)
			return
	_apply_config()
	_show(&"match", null)
	session = NetSession.new() if Net.is_active() else MatchSession.new()
	if CmdArgs.autotest:
		session.warmup_sec = 0.25
	if CmdArgs.extra.has("warmup"):
		session.warmup_sec = CmdArgs.extra["warmup"].to_float()
	if (CmdArgs.is_perf_run() or perf_tour != null) and not Net.is_active():
		session.seed_value = CmdArgs.get_perf_seed()
	session.finished.connect(_on_match_finished)
	add_child(session)
	session.add_child(MatchHud.new(session))
	session.finish_loading()
	AudioHook.music(&"match")
	take_mouse()
	if CmdArgs.extra.has("watch"):
		session.add_child(MatchWatch.new(session))
	_start_perf()
	if dev_ui != null:
		dev_ui.on_session_started()


func start_sandbox(recipe: SandboxRecipe) -> void:
	end_session()
	_in_sandbox = true
	_show(&"match", null)
	var sandbox: SandboxSession = SandboxSession.new()
	sandbox.recipe = recipe
	sandbox.console = console
	session = sandbox
	add_child(sandbox)
	sandbox.finish_loading()
	AudioHook.music(&"match")
	_start_perf()
	take_mouse()
	dev_ui.on_session_started()


## Removes every trace of the current match: characters, HUD, pause state, scores. A net match stays connected, for the next one.
func end_session() -> void:
	if session == null:
		return
	_leave_perf()
	Net.shut_match()
	get_tree().paused = false
	_release_mouse()
	remove_child(session)
	session.queue_free()
	session = null
	Game.reset_match()
	if console != null:
		console.cheats = false


## Another window came to the front, or the pad in use is gone: free the mouse and wait for the player.
func on_focus_lost() -> void:
	if dev_ui == null or not dev_ui.is_open(): # There the mouse is free anyway, and the game is meant to run on.
		pause()


func pause() -> void:
	if screen != &"match" or session == null or session.is_over():
		return
	if Net.is_active():
		InputHold.hold(session.controller, &"menu") # The match goes on; only this player lets go of the keys.
	else:
		get_tree().paused = true
	_release_mouse()
	_show_pause_menu()


func resume() -> void:
	if session == null or not (screen == &"pause" or screen == &"pause_settings"):
		return
	_show(&"match", null)
	get_tree().paused = false
	InputHold.release(session.controller, &"menu")
	take_mouse()


## Locks the mouse for play, unless there is something on the screen that needs it.
func take_mouse() -> void:
	if session != null and screen == &"match" and not session.is_over() and (dev_ui == null or not dev_ui.is_open()):
		session.controller.set_mouse_captured(true)


func _show_pause_menu() -> void:
	_show(&"pause", PauseMenu.new(dev_ui != null))


func _show(screen_name: StringName, menu: Control) -> void:
	if _menu != null:
		_ui.remove_child(_menu)
		_menu.queue_free()
		_menu = null
	screen = screen_name
	_update_console()
	_menu = menu
	if menu == null:
		return
	if menu is MenuScreen:
		(menu as MenuScreen).action.connect(do_action)
		(menu as MenuScreen).option_chosen.connect(set_option)
	_ui.add_child(menu)


func _update_console() -> void:
	var wanted: bool = DevTools.is_enabled() or _in_sandbox
	if wanted and console == null:
		console = DevConsole.new(self)
		add_child(console)
		dev_ui = DevUi.new(console)
		console.add_child(dev_ui)
	elif not wanted and console != null:
		if session != null and console.cheats:
			SandboxTools.of(session).free() # Ends whatever was cheated.
		console.queue_free()
		console = null
		dev_ui = null
	if dev_ui != null:
		dev_ui.on_screen_changed()


func _on_match_finished(winning_team: int) -> void:
	# Deferred so the kill that ended the match finishes reporting first.
	_show_results.call_deferred(winning_team, session)


func _show_results(winning_team: int, of: MatchSession) -> void:
	if session == null or session != of:
		return
	_leave_perf()
	get_tree().paused = false
	_release_mouse()
	_show(&"results", ResultsScreen.new(session, winning_team))


func _release_mouse() -> void:
	if session != null and session.controller != null:
		session.controller.set_mouse_captured(false)


# --- Performance report -------------------------------------------------------------------------

func _add_perf() -> void:
	add_child(perf)
	_overlay = PerfOverlay.new(perf)
	add_child(_overlay)
	perf.run_ended.connect(_on_perf_run_ended)
	get_tree().create_timer(0.0).timeout.connect(perf.mark_launched)


## Whether this match is to be measured. Nothing of that runs otherwise.
func wants_perf() -> bool:
	if CmdArgs.is_perf_run() or perf_tour != null:
		return true
	var needed: bool = Perf.is_available() and (Perf.switches != 0 or PerfOverlay.get_level() > 0)
	return not Perf.disabled and (needed or Perf.asked or _measure_this_match or UserSettings.measure_matches)


## Begins or ends measuring in the middle of a match, after something has changed what `wants_perf` says.
func update_perf() -> void:
	perf.apply_switches()
	if not _in_match or wants_perf() == perf.recording:
		return
	if perf.recording:
		_end_perf()
	else:
		perf.start(session)
		perf.began_sec = float(Engine.get_physics_frames() - _match_began) / Engine.physics_ticks_per_second


func _start_perf() -> void:
	_in_match = true
	_overlay.in_match = true
	_match_began = Engine.get_physics_frames()
	if not wants_perf():
		perf.forget()
		return
	if CmdArgs.is_perf_run():
		# The same work on every machine. One that is too slow for real time gets as much time again, twice.
		perf.run_ticks = int(CmdArgs.get_perf_run_sec() * Engine.physics_ticks_per_second)
		perf.run_sec = CmdArgs.get_perf_run_sec() * 3.0
	perf.start(session)


func _leave_perf() -> void:
	_end_perf()
	_in_match = false
	_overlay.in_match = false
	_measure_this_match = false


## Files belong to matches somebody played: not to tests, scripted runs and the sandbox.
func _end_perf() -> void:
	if not perf.recording:
		return
	var is_match: bool = not session is SandboxSession and not CmdArgs.is_automated() and DisplayServer.get_name() != "headless"
	perf.stop()
	if CmdArgs.is_perf_run() or (is_match and perf.recorded_sec > PerfRecorder.OPENING_SEC):
		save_perf_report()


## The same match keeps its one file, however often the report is looked at.
func save_perf_report() -> PerfReport:
	var report: PerfReport = PerfReport.from_recorder(perf)
	report.file_path = perf.file_path
	var error: Error = report.save()
	if error != OK:
		push_warning("App: cannot write the performance report: %s" % error_string(error))
		report.file_path = ""
	else:
		perf_files = perf.store_beside(report)
	perf.file_path = report.file_path
	return report


## `--perf-run`: the report is out, the game closes.
func _on_perf_run_ended() -> void:
	perf.stop()
	var report: PerfReport = save_perf_report()
	print("\n%s\n\nfull report: %s" % [report.text.get_slice("\nMATCH\n", 0).strip_edges(), ProjectSettings.globalize_path(report.file_path)])
	print("fingerprint: %s" % perf.fingerprint.get_text())
	for ending: String in perf_files:
		print("beside it:   *%s (%.1f MB)" % [ending, FileAccess.get_size(report.file_path.trim_suffix(".txt") + ending) / 1048576.0])
	get_tree().quit()


## Why there can be no tour now, or "". It begins with the next frame, and ends in the main menu or, from the command line, the game.
func start_perf_tour(spec: String) -> String:
	var error: String = "a tour is running" if perf_tour != null else PerfTour.get_error(spec)
	if error.is_empty():
		_tour.call_deferred(spec)
	return error


func _tour(spec: String) -> PerfTour:
	end_session()
	net_role = &""
	perf_tour = PerfTour.new(self, spec)
	add_child(perf_tour)
	print(perf_tour.get_announcement())
	await perf_tour.run()
	var tour: PerfTour = perf_tour
	perf_tour = null
	if tour.cancelled:
		print("tour: ended early, nothing is saved")
	else:
		print("\n%s\nsaved as: %s" % [tour.text, ProjectSettings.globalize_path(tour.file_path)])
	if not CmdArgs.extra.has("perf-tour"):
		get_tree().paused = false
		show_main("TOUR ENDED EARLY" if tour.cancelled else "TOUR SAVED: %s" % ProjectSettings.globalize_path(tour.file_path))
	tour.queue_free()
	return tour


func _tour_and_quit() -> void:
	var spec: String = CmdArgs.extra["perf-tour"]
	var error: String = "not with --host or --join" if CmdArgs.extra.has("host") or CmdArgs.extra.has("join") else PerfTour.get_error(spec)
	if not error.is_empty():
		printerr("--perf-tour: " + error)
		get_tree().quit.call_deferred(1)
		return
	await _tour(spec)
	get_tree().quit()


# --- Net matches --------------------------------------------------------------------------------

func _introduce_ourselves() -> void:
	UserSettings.save_settings() # The name may be new.
	Net.me = NetCodec.Hello.new()
	Net.me.name = NetCodec.clean_name(CmdArgs.extra.get("name", UserSettings.player_name))
	Net.me.team = _team if net_role == &"host" else options[&"team"]
	Net.me.avatar = options[&"avatar"]


func _connect() -> void:
	if screen.is_empty() and CmdArgs.extra.get("join", "-").is_empty(): # `--join` alone, at the start.
		_find_and_join()
		return
	var address: String = UserSettings.join_address
	if screen.is_empty() and not CmdArgs.extra.get("join", "").is_empty(): # Only at the start.
		address = CmdArgs.extra["join"]
	_join(address)


## The same host once more, after the connection was lost.
func _rejoin() -> void:
	net_role = &"join"
	_join(_joined)


func _join(address: String) -> void:
	_joined = address
	_introduce_ourselves()
	var error: String = Net.join(address, CmdArgs.extra.get("port", str(Net.DEFAULT_PORT)).to_int())
	if not error.is_empty():
		show_join(error)
		return
	_show(&"connecting", ConnectingScreen.new(address))


## The first match on the local network that can be joined. Cancel ends the search with the screen.
func _find_and_join() -> void:
	var waiting: ConnectingScreen = ConnectingScreen.new("A match on this network", "SEARCHING")
	_show(&"connecting", waiting)
	var finder: LanBeacon = LanBeacon.new()
	waiting.add_child(finder)
	finder.first_found.connect(func(entry: LanBeacon.Entry) -> void:
		if entry == null:
			var reason: String = "No match found on this network" if finder.entries.is_empty() else "No match on this network can be joined"
			print("Net: ", reason)
			show_main(reason)
		else:
			print("Net: found %s's match, joining" % entry.name)
			_join(entry.get_address(true)), CONNECT_DEFERRED) # Not while the finder is reading its packets.
	if not finder.search(FIND_SEC):
		show_main("Cannot look for matches here")


## Also in the middle of a match or on its results: the host has started another one.
func _on_welcomed(welcome: NetCodec.Welcome) -> void:
	_welcome = welcome
	_launch(start_match)


func _on_net_closed(reason: String) -> void:
	if screen == &"connecting":
		show_join(reason)
	else:
		_leave_for_menu()
		_show(&"disconnected", DisconnectedScreen.new(reason))


# --- Config and scripted runs -------------------------------------------------------------------

func _apply_config() -> void:
	if Net.mode == Net.Mode.CLIENT:
		Game.config = _welcome.config
		Game.config.player_team = NetSeats.team_of(Net.seat)
		Game.config.player_avatar = options[&"avatar"]
		return
	var config: MatchConfig = MatchConfig.new()
	config.kill_limit = options[&"kill_limit"]
	config.time_limit_sec = float(options[&"time_limit_min"]) * 60.0
	if CmdArgs.extra.has("time-limit"):
		config.time_limit_sec = CmdArgs.extra["time-limit"].to_float()
	config.difficulty = options[&"difficulty"]
	if screen != &"loading" and screen != &"results" and options[&"team"] >= 0:
		_team = options[&"team"]
	if CmdArgs.is_perf_run() or perf_tour != null: # Goes on for as long as asked.
		config.kill_limit = 999
		config.time_limit_sec = 0.0
	config.player_team = _team
	config.player_avatar = options[&"avatar"]
	config.map = options[&"map"]
	if Net.is_host():
		if not options[&"bots"]:
			config.bot_count = 0
		config.player_team = NetSeats.team_of(Net.seat)
	Game.config = config


func _read_args() -> void:
	options[&"bots"] = UserSettings.host_bots
	if CmdArgs.extra.has("no-bots"): # For this run only, like the others here.
		options[&"bots"] = false
	elif CmdArgs.extra.has("bots"):
		options[&"bots"] = true
	if CmdArgs.extra.has("kill-limit"):
		options[&"kill_limit"] = CmdArgs.extra["kill-limit"].to_int()
	if MapList.SCENES.has(StringName(CmdArgs.extra.get("map", ""))):
		options[&"map"] = StringName(CmdArgs.extra["map"])
	var difficulty: int = ["easy", "normal", "hard"].find(CmdArgs.extra.get("difficulty", "").to_lower())
	if difficulty >= 0:
		options[&"difficulty"] = difficulty
	var team: int = ["cyan", "amber"].find(CmdArgs.extra.get("team", "").to_lower())
	if team >= 0:
		options[&"team"] = team
		_team = team


## `--menu-shot=main|setup|settings|character|loading|pause|perf|results`
func _show_for_screenshot(shot: StringName) -> void:
	match shot:
		&"setup": show_setup()
		&"settings": show_settings()
		&"character": show_character_select()
		&"loading": _show(&"loading", LoadingScreen.new())
		&"pause":
			start_match()
			await get_tree().create_timer(1.0).timeout
			pause()
		&"perf":
			start_match()
			await get_tree().create_timer(6.0).timeout
			show_perf()
		&"results":
			start_match()
			await get_tree().create_timer(1.5).timeout
			Game.end_match()
		_: show_main()

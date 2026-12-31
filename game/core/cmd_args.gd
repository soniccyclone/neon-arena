extends Node
## Autoload `CmdArgs`: parses the args after `--` and runs scripted, self-quitting runs.
##   --autotest            skip menus, a bot plays for the human, never capture the mouse
##   --scripted            a test drives the real UI with synthesized input: never capture the mouse,
##                         ignore the saved settings and window focus
##   --frames=N            quit after N rendered frames
##   --screenshot=PATH     save the viewport as PNG just before quitting (needs --frames)
## Where the time goes only the dev build can tell (version ending in .dev). The normal one answers these with a line that says so; --perf-run and --perf give a
## report of the frame times there, --perf-overlay the time of a frame.
##   --perf-run[=SEC]      measure a match for SEC seconds (default 60) with a bot playing for the human and the saved settings, write
##                         the performance report, print it, quit. Always the same match, the same number of ticks long:
##     --perf-seed=N       another one (default 1), 0 = left to chance; --map=NAME, --difficulty=NAME as ever
##   --perf-tour[=long][,6s][,ITEM,...]    plays the same stretch again and again with one thing taken out at a time and tells what each costs (`PerfTour`);
##                         says first how long it takes, about 5 minutes; with --perf-seed, --map, --perf-label
##   --perf-label=NAME     what to call this machine or run in reports, which never say by themselves: laptop-battery
##   --perf-levels=NAMES   measure more closely: detail,queries,slow,frames,trace or all (`Perf.Switch`)
##   --perf-slow-ms=N, --perf-slow-tick-ms=N    from where on a frame or tick is slow
##   --perf-trace[=SEC[@FROM]]    write a trace of so many seconds (default 10)
##   --perf                measure matches that are simply played (else nothing is measured unless something of the above needs it)
##   --no-perf             measure nothing, whatever the settings say
##   --max-seconds=N       hard limit for any of the above (default 90); the process is killed after it
##   --perf-on=NAMES, --perf-off=NAMES     switch single changes made for speed (`PerfSwitches`)
## Unknown `--key=value` / `--key` args are available through `extra`.

const DEFAULT_MAX_SECONDS: float = 90.0
const DEFAULT_PERF_SECONDS: float = 60.0

var autotest: bool = false
var scripted: bool = false
var frames: int = 0
var screenshot_path: String = ""
var extra: Dictionary[String, String] = {}

var _frame: int = 0
var _finishing: bool = false
var _watchdog: Thread
var _quitting: bool = false


func _init() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var key: String = arg.trim_prefix("--").get_slice("=", 0)
		var value: String = arg.substr(arg.find("=") + 1) if arg.contains("=") else ""
		match key:
			"autotest": autotest = true
			"scripted": scripted = true
			"frames": frames = value.to_int()
			"screenshot": screenshot_path = value
			_: extra[key] = value
	PerfSwitches.read(extra)
	for name: String in Perf.read(extra):
		printerr("--perf-levels: there is no %s, only %s, all" % [name, ", ".join(Perf.SWITCH_NAMES.keys())])
	if not Perf.is_available() and extra.keys().any(func(key: String) -> bool: return key in ["perf", "perf-run", "perf-tour", "perf-levels", "perf-trace", "perf-overlay"]):
		print("PERFORMANCE: %s" % Perf.why_not())
	if is_measuring():
		autotest = true
	if not screenshot_path.is_empty() and frames <= 0:
		frames = 120


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(frames > 0)
	# A performance run is to be like playing: the player's vsync, no frame limit, and it ends by itself.
	if is_automated() and DisplayServer.get_name() != "headless" and (not is_measuring() or extra.has("max-seconds")):
		if not is_measuring():
			# A hidden window must never block the run.
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 60
		_watchdog = Thread.new()
		_watchdog.start(_watch.bind(extra.get("max-seconds", str(DEFAULT_MAX_SECONDS)).to_float()))


func _exit_tree() -> void:
	_quitting = true
	if _watchdog != null:
		_watchdog.wait_to_finish()


func _process(_delta: float) -> void:
	_frame += 1
	if _frame >= frames and not _finishing:
		_finishing = true
		if not screenshot_path.is_empty():
			save_screenshot(screenshot_path)
		get_tree().quit()


## True in any run without a person at the controls.
func is_automated() -> bool:
	return autotest or scripted or frames > 0 or extra.has("menu-shot")


func is_perf_run() -> bool:
	return extra.has("perf-run")


## A performance run or a tour: a match for the numbers, but drawn and paced as for a player.
func is_measuring() -> bool:
	return is_perf_run() or extra.has("perf-tour")


## Seconds to measure, 0 = no performance run.
func get_perf_run_sec() -> float:
	if not is_perf_run():
		return 0.0
	var sec: float = extra["perf-run"].to_float()
	return sec if sec > 0.0 else DEFAULT_PERF_SECONDS


## The match of a performance run. 0 = left to chance.
func get_perf_seed() -> int:
	return extra.get("perf-seed", "1").to_int()


## Saves the viewport now. Renders by itself, so it works while the desktop is not presenting the
## window (hidden, screen locked), when `frame_post_draw` never comes.
func save_screenshot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		push_warning("CmdArgs: no screenshot in headless mode")
		return
	RenderingServer.force_draw()
	if path.is_relative_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err: Error = get_viewport().get_texture().get_image().save_png(path)
	print("CmdArgs: screenshot %s -> %s" % [path, error_string(err)])


## Runs on its own thread, so it also ends a run whose main loop is stuck.
func _watch(limit_sec: float) -> void:
	var began: int = Time.get_ticks_msec()
	while not _quitting:
		OS.delay_msec(100)
		if Time.get_ticks_msec() - began > limit_sec * 1000.0:
			printerr("CmdArgs: still running after %.0f s, killing the process" % limit_sec)
			OS.kill(OS.get_process_id())

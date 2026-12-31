class_name PerfHardware
extends RefCounted
## What the game runs on and with which settings, as [label, value] rows for `PerfReport`.
## Never add anything that names a person or a machine here: no user, host, path, address or serial number, and no model of a processor or graphics card.
## Reports get published. To tell machines apart the player gives them a name with `--perf-label=NAME`.

const NOT_AVAILABLE: String = "not available"
const WINDOW_MODES: Dictionary[DisplayServer.WindowMode, String] = {
	DisplayServer.WINDOW_MODE_WINDOWED: "window", DisplayServer.WINDOW_MODE_MINIMIZED: "minimised",
	DisplayServer.WINDOW_MODE_MAXIMIZED: "maximised window", DisplayServer.WINDOW_MODE_FULLSCREEN: "full screen",
	DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN: "exclusive full screen"}
const VSYNC_MODES: Dictionary[DisplayServer.VSyncMode, String] = {
	DisplayServer.VSYNC_DISABLED: "off", DisplayServer.VSYNC_ENABLED: "on", DisplayServer.VSYNC_ADAPTIVE: "adaptive",
	DisplayServer.VSYNC_MAILBOX: "mailbox"}


static func get_rows() -> Array[Array]:
	var version: Dictionary = Engine.get_version_info()
	var rows: Array[Array] = [
		["system", OS.get_name()],
		["processor", "%d threads%s" % [OS.get_processor_count(), _get_cores()]],
		["processor speed", _get_cpu_policy()],
		["power source", _get_power()],
		["renderer", _get_renderer()],
		["build", "debug" if OS.is_debug_build() else "release"],
		["game", "Neon Arena %s" % get_version()],
		["engine", "Godot %d.%d.%d %s" % [version.major, version.minor, version.patch, version.status]],
		["C++ part", Native.describe()],
		["flavour", Perf.get_flavour()],
	]
	return rows


## The options that cost or save frame time, and what they come to on this screen. `vsync_mode` and `max_fps`: as they were in the match.
static func get_settings(window: Window, vsync_mode: int, max_fps: int) -> Array[Array]:
	var headless: bool = DisplayServer.get_name() == "headless"
	var scale: float = window.scaling_3d_scale
	var size: Vector2i = window.size
	var height: int = UserSettings.render_height
	return [
		["window", NOT_AVAILABLE if headless else "%d x %d, %s" % [size.x, size.y, WINDOW_MODES.get(DisplayServer.window_get_mode(), "?")]],
		["render scale option", "native" if height == 0 else "%dp" % height],
		["3D view drawn at", "%d x %d (scale %.2f)" % [roundi(size.x * scale), roundi(size.y * scale), scale]],
		["vsync", NOT_AVAILABLE if headless else str(VSYNC_MODES.get(vsync_mode, "?"))],
		["frame limit", "none" if max_fps == 0 else "%d fps" % max_fps],
		["field of view", "%.0f" % UserSettings.fov],
		["antialiasing (MSAA)", ["off", "2x", "4x", "8x"][window.msaa_3d]],
		["ticks", "%d a second, at most %d per frame" % [Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame]],
		["speed switches", "as they come" if PerfSwitches.get_changed().is_empty() else PerfSwitches.get_changed()],
	]


## Seconds between two pictures of the screen, 0 = unknown.
static func get_refresh_rate() -> float:
	return maxf(0.0, DisplayServer.screen_get_refresh_rate()) if DisplayServer.get_name() != "headless" else 0.0


static func get_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "source"))


static func _get_cores() -> String:
	for line: String in _read_lines("/proc/cpuinfo"):
		if line.begins_with("cpu cores"):
			return ", %s cores" % line.get_slice(":", 1).strip_edges()
	return ""


## On a laptop these decide a lot.
static func _get_cpu_policy() -> String:
	var folder: String = "/sys/devices/system/cpu/cpu0/cpufreq/"
	var governor: String = _read(folder + "scaling_governor")
	if governor.is_empty():
		return NOT_AVAILABLE
	var parts: PackedStringArray = ["governor " + governor]
	var preference: String = _read(folder + "energy_performance_preference")
	if not preference.is_empty():
		parts.append("preference " + preference)
	var profile: String = _read("/sys/firmware/acpi/platform_profile")
	if not profile.is_empty():
		parts.append("power profile " + profile)
	return ", ".join(parts)


## How fast the core runs that this program's main thread is on, GHz, right now. 0 where the system does not say. A laptop that saves
## power may stay far below what its processor can do. Asking takes the kernel a moment, so only this one core, and not every frame.
static func read_clock() -> float:
	if OS.get_name() != "Linux":
		return 0.0
	# Field 39, counted from behind the program's name, which may have spaces in it.
	var fields: PackedStringArray = _read("/proc/self/stat").get_slice(") ", 1).split(" ")
	return _read("/sys/devices/system/cpu/cpu%s/cpufreq/scaling_cur_freq" % fields[36]).to_float() / 1e6 if fields.size() > 36 else 0.0


## The most the game has had in memory, MB. -1 = not available.
static func get_process_peak_mb() -> float:
	for line: String in _read_lines("/proc/self/status"):
		if line.begins_with("VmHWM:"):
			return line.trim_prefix("VmHWM:").to_float() / 1024.0
	return -1.0


## The way of drawing and the version of the driver's interface. What stands behind the numbers may name the driver or the card, so it goes.
static func _get_renderer() -> String:
	var digits: RegEx = RegEx.create_from_string("^[0-9]+(\\.[0-9]+)*")
	var found: RegExMatch = digits.search(RenderingServer.get_video_adapter_api_version())
	var version: String = found.get_string() if found != null else "version " + NOT_AVAILABLE
	return "%s, %s %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(), version]


## 1 = on mains, 0 = on battery, -1 = not known: no battery, or not Linux, where Godot does not say.
static func read_plugged() -> int:
	var folder: String = "/sys/class/power_supply/"
	var plugged: bool = false
	var battery: bool = false
	for supply: String in _list(folder):
		if _read(folder + supply + "/type") == "Battery":
			battery = battery or _read(folder + supply + "/scope") != "Device" # Not that of a mouse.
		elif _read(folder + supply + "/online") == "1":
			plugged = true
	return -1 if not battery else int(plugged)


static func _get_power() -> String:
	match read_plugged():
		1:
			return "mains"
		0:
			return "BATTERY"
	return "no battery found" if OS.get_name() == "Linux" else NOT_AVAILABLE


static func _or_missing(value: String) -> String:
	return value.strip_edges() if not value.strip_edges().is_empty() else NOT_AVAILABLE


static func _list(folder: String) -> PackedStringArray:
	return DirAccess.get_directories_at(folder) if OS.get_name() == "Linux" and DirAccess.dir_exists_absolute(folder) else PackedStringArray()


static func _read(path: String) -> String:
	var lines: PackedStringArray = _read_lines(path)
	return lines[0].strip_edges() if not lines.is_empty() else ""


## Files of the Linux kernel say they are empty, so they have to be read line by line.
static func _read_lines(path: String) -> PackedStringArray:
	var lines: PackedStringArray = []
	if OS.get_name() != "Linux" or not FileAccess.file_exists(path):
		return lines
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	while file != null and lines.size() < 200:
		var line: String = file.get_line()
		if line.is_empty() and file.eof_reached():
			break
		lines.append(line)
	return lines

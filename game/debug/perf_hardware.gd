class_name PerfHardware
extends RefCounted
## What the game runs on and with which settings, as [label, value] rows for `PerfReport`.
## Never add anything that names a person or a machine here: no user, host, path, address or serial number. Reports get published.

const NOT_AVAILABLE: String = "not available"
const VENDORS: Dictionary[String, String] = {"0x1002": "AMD", "0x10de": "NVIDIA", "0x8086": "Intel"}
const WINDOW_MODES: Dictionary[DisplayServer.WindowMode, String] = {
	DisplayServer.WINDOW_MODE_WINDOWED: "window", DisplayServer.WINDOW_MODE_MINIMIZED: "minimised",
	DisplayServer.WINDOW_MODE_MAXIMIZED: "maximised window", DisplayServer.WINDOW_MODE_FULLSCREEN: "full screen",
	DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN: "exclusive full screen"}
const VSYNC_MODES: Dictionary[DisplayServer.VSyncMode, String] = {
	DisplayServer.VSYNC_DISABLED: "off", DisplayServer.VSYNC_ENABLED: "on", DisplayServer.VSYNC_ADAPTIVE: "adaptive",
	DisplayServer.VSYNC_MAILBOX: "mailbox"}
## The graphics rows of a browser: what WebGL admits to.
const WEB_GPU: String = """(() => { const gl = document.createElement('canvas').getContext('webgl2');
	const more = gl && gl.getExtension('WEBGL_debug_renderer_info');
	return gl ? String(gl.getParameter(more ? more.UNMASKED_RENDERER_WEBGL : gl.RENDERER)) : ''; })()"""

static var _driver: PackedStringArray = []
static var _driver_read: bool = false


static func get_rows() -> Array[Array]:
	var web: bool = OS.has_feature("web")
	var version: Dictionary = Engine.get_version_info()
	var gpu: String = str(JavaScriptBridge.eval(WEB_GPU, true)) if web else RenderingServer.get_video_adapter_name()
	var rows: Array[Array] = [
		["system", _get_system()],
		["processor", "%s, %s threads%s" % [_or_missing(OS.get_processor_name()), OS.get_processor_count(), _get_cores()]],
		["processor speed", _get_cpu_policy()],
		["memory", _get_memory()],
		["graphics card", _or_missing(gpu)],
		["graphics maker", _or_missing(RenderingServer.get_video_adapter_vendor())],
		["all graphics cards", _get_cards()],
		["graphics driver", _get_driver()],
		["graphics API", "%s, %s" % [_or_missing(RenderingServer.get_video_adapter_api_version()), RenderingServer.get_current_rendering_driver_name()]],
		["power", _get_power()],
		["screen", _get_screen()],
		["game", "Neon Arena %s, %s" % [get_version(), "debug build" if OS.is_debug_build() else "release build"]],
		["engine", "Godot %s, %s" % [version.string, RenderingServer.get_current_rendering_method()]],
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
	return str(ProjectSettings.get_setting("application/config/version", "dev"))


static func _get_system() -> String:
	if OS.has_feature("web"):
		return "browser: %s" % JavaScriptBridge.eval("navigator.userAgent", true)
	var name: String = OS.get_name()
	if name == "Linux":
		return "%s, kernel %s, %s" % [OS.get_distribution_name() + " " + OS.get_version(), _or_missing(_read("/proc/sys/kernel/osrelease")), DisplayServer.get_name()]
	return "%s %s" % [name, OS.get_version_alias()]


static func _get_cores() -> String:
	for line: String in _read_lines("/proc/cpuinfo"):
		if line.begins_with("cpu cores"):
			return ", %s cores" % line.get_slice(":", 1).strip_edges()
	return ""


## On a laptop these decide a lot.
static func _get_cpu_policy() -> String:
	var folder: String = "/sys/devices/system/cpu/cpu0/cpufreq/"
	var khz: String = _read(folder + "cpuinfo_max_freq")
	if khz.is_empty():
		return NOT_AVAILABLE
	var parts: PackedStringArray = ["up to %.1f GHz" % (khz.to_float() / 1e6), "governor " + _or_missing(_read(folder + "scaling_governor"))]
	var preference: String = _read(folder + "energy_performance_preference")
	if not preference.is_empty():
		parts.append("preference " + preference)
	var profile: String = _read("/sys/firmware/acpi/platform_profile")
	if not profile.is_empty():
		parts.append("power profile " + profile)
	return ", ".join(parts)


## How fast the core runs that this program's main thread is on, GHz, right now. 0 where the system does not say. A laptop that saves
## power may stay far below what `get_rows` calls its speed. Asking takes the kernel a moment, so only this one core, and not every frame.
static func read_clock() -> float:
	if OS.get_name() != "Linux":
		return 0.0
	# Field 39, counted from behind the program's name, which may have spaces in it.
	var fields: PackedStringArray = _read("/proc/self/stat").get_slice(") ", 1).split(" ")
	return _read("/sys/devices/system/cpu/cpu%s/cpufreq/scaling_cur_freq" % fields[36]).to_float() / 1e6 if fields.size() > 36 else 0.0


static func _get_memory() -> String:
	if OS.has_feature("web"):
		var gigabytes: Variant = JavaScriptBridge.eval("navigator.deviceMemory || 0", true)
		return "about %s GB or more" % gigabytes if gigabytes else NOT_AVAILABLE
	var info: Dictionary = OS.get_memory_info()
	if info.physical <= 0:
		return NOT_AVAILABLE
	var text: String = "%.1f GB" % (info.physical / 1073741824.0)
	return text + (", %.1f GB available" % (info.available / 1073741824.0) if info.available > 0 else "")


## The most the game has had in memory, MB. -1 = not available.
static func get_process_peak_mb() -> float:
	for line: String in _read_lines("/proc/self/status"):
		if line.begins_with("VmHWM:"):
			return line.trim_prefix("VmHWM:").to_float() / 1024.0
	return -1.0


## All cards of a Linux machine: tells whether a laptop leaves a faster one unused.
static func _get_cards() -> String:
	var found: PackedStringArray = []
	for card: String in _list("/sys/class/drm"):
		if card.begins_with("card") and card.trim_prefix("card").is_valid_int():
			var device: String = "/sys/class/drm/%s/device/" % card
			var vendor: String = _read(device + "vendor")
			if not vendor.is_empty():
				found.append("%s %s" % [VENDORS.get(vendor, vendor), _read(device + "device")])
	return ", ".join(found) if not found.is_empty() else NOT_AVAILABLE


static func _get_driver() -> String:
	if not _driver_read: # Asks other programs on Linux, once is enough.
		_driver_read = true
		_driver = OS.get_video_adapter_driver_info() if DisplayServer.get_name() != "headless" else PackedStringArray()
	return " ".join(_driver) if not "".join(_driver).is_empty() else NOT_AVAILABLE


## Linux only: Godot itself does not say.
static func _get_power() -> String:
	var folder: String = "/sys/class/power_supply/"
	var plugged: bool = false
	var battery: String = ""
	for supply: String in _list(folder):
		var type: String = _read(folder + supply + "/type")
		if type == "Battery" and _read(folder + supply + "/scope") != "Device": # Not that of a mouse.
			battery = "%s %%, %s" % [_read(folder + supply + "/capacity"), _read(folder + supply + "/status").to_lower()]
		elif type != "Battery" and _read(folder + supply + "/online") == "1":
			plugged = true
	if battery.is_empty():
		return "no battery found" if OS.get_name() == "Linux" else NOT_AVAILABLE
	return "%s (battery %s)" % ["plugged in" if plugged else "ON BATTERY", battery]


static func _get_screen() -> String:
	if DisplayServer.get_name() == "headless":
		return NOT_AVAILABLE
	var size: Vector2i = DisplayServer.screen_get_size()
	var rate: float = get_refresh_rate()
	return "%d x %d, %s, scale %.2f" % [size.x, size.y, "%.0f Hz" % rate if rate > 0.0 else "refresh rate not available", DisplayServer.screen_get_scale()]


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

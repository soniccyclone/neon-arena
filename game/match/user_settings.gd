extends Node
## Autoload `UserSettings`: player options, saved to user://settings.cfg and applied at startup.
## Change a value with `set_value`, which applies it at once; call `save_settings` to persist.

signal changed()

const SECTION: String = "settings"
const KEYS: Array[StringName] = [&"mouse_sensitivity", &"invert_y", &"fov", &"master_volume",
		&"sfx_volume", &"music_volume", &"fullscreen", &"vsync", &"render_height", &"aim_toggle",
		&"developer_tools", &"pad_look_x", &"pad_look_y", &"pad_invert_y", &"pad_dead_zone", &"pad_curve",
		&"pad_aim_assist", &"pad_sprint_toggle", &"pad_vibration", &"join_address"]
## Frames per second without vsync (`never_wait`) if the screen does not say how many it shows.
const USUAL_REFRESH_RATE: float = 60.0
## Buses a volume slider drives.
const BUSES: Dictionary[StringName, Array] = {
	&"master_volume": [&"Master"], &"sfx_volume": [&"SFX", &"UI"], &"music_volume": [&"Music"]}

var _view: ViewTuning = preload("res://game/tuning/view.tres")
var path: String = "user://settings.cfg"
var mouse_sensitivity: float = _view.mouse_sensitivity
var invert_y: bool = _view.invert_y
## The aim button switches the iron sights on and off, instead of holding them up.
var aim_toggle: bool = false
## Vertical field of view, degrees.
var fov: float = _view.camera_fov
## Linear 0..1, relative to the levels in default_bus_layout.tres.
var master_volume: float = 1.0
var sfx_volume: float = 1.0
var music_volume: float = 1.0
var fullscreen: bool = false
var vsync: bool = true
## Rows of pixels the 3D view is drawn with before it is stretched (bilinear) to the window; the HUD
## and menus always use the window's own resolution. 0 = native. Never draws more than the window has.
var render_height: int = 0
## The switch for everything in `game/sandbox/`: the menu entry, the sandbox and the console. See `DevTools`.
var developer_tools: bool = false
## Gamepad. Degrees per second with the right stick fully tilted.
var pad_look_x: float = 220.0
var pad_look_y: float = 140.0
var pad_invert_y: bool = false
## Share of the way that does nothing, for both sticks.
var pad_dead_zone: float = 0.15
## Exponent: 1 = turning speed follows the tilt evenly, higher = finer aim near the middle.
var pad_curve: float = 1.8
## How much slower the stick turns the view over an enemy, 0 = no aim assist. Never for the mouse.
var pad_aim_assist: float = 0.35
## A click of the left stick switches sprint on and off, instead of holding it.
var pad_sprint_toggle: bool = true
var pad_vibration: bool = true
## The host joined last.
var join_address: String = ""
## Not an option and not saved: `Net` sets it for as long as a net match runs. A hidden window can wait for the screen for ever, so then
## the picture does not wait for it, whatever `vsync` says, and the frame rate is held at that of the screen instead.
var never_wait: bool = false: set = set_never_wait

var _base_db: Dictionary[StringName, float] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for buses: Array in BUSES.values():
		for bus: StringName in buses:
			var index: int = AudioServer.get_bus_index(bus)
			if index >= 0:
				_base_db[bus] = AudioServer.get_bus_volume_db(index)
	# Headless runs (tests, imports) must not depend on the player's saved options.
	if DisplayServer.get_name() != "headless":
		if not CmdArgs.scripted:
			load_settings()
		if CmdArgs.extra.has("render-height"):
			render_height = CmdArgs.extra["render-height"].to_int()
		get_window().size_changed.connect(_apply_render_scale)
		apply()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_fullscreen") and not event.is_echo():
		set_value(&"fullscreen", not fullscreen)
		save_settings()
		get_viewport().set_input_as_handled()


func set_value(key: StringName, value: Variant) -> void:
	assert(KEYS.has(key))
	set(key, value)
	apply()
	changed.emit()


func set_never_wait(value: bool) -> void:
	if never_wait == value:
		return
	never_wait = value
	if not CmdArgs.is_automated() or DisplayServer.get_name() == "headless": # Else CmdArgs has seen to it.
		var rate: float = DisplayServer.screen_get_refresh_rate() if DisplayServer.get_name() != "headless" else 0.0
		# Whoever plays without vsync wants every picture there is.
		Engine.max_fps = ceili(maxf(rate, USUAL_REFRESH_RATE)) if value and vsync else 0
	_apply_window()


func apply() -> void:
	_view.mouse_sensitivity = mouse_sensitivity
	_view.invert_y = invert_y
	_view.camera_fov = fov
	for key: StringName in BUSES:
		for bus: StringName in BUSES[key]:
			if _base_db.has(bus):
				var index: int = AudioServer.get_bus_index(bus)
				var volume: float = get(key)
				AudioServer.set_bus_volume_db(index, _base_db[bus] + linear_to_db(maxf(volume, 0.0001)))
				AudioServer.set_bus_mute(index, volume <= 0.001)
	_apply_render_scale()
	_apply_window()


func save_settings() -> void:
	if CmdArgs.scripted:
		return
	var file: ConfigFile = ConfigFile.new()
	for key: StringName in KEYS:
		file.set_value(SECTION, key, get(key))
	var error: Error = file.save(path)
	if error != OK:
		push_warning("UserSettings: cannot save %s (%s)" % [path, error_string(error)])


## Keeps current values for anything missing or of the wrong type.
func load_settings() -> void:
	var file: ConfigFile = ConfigFile.new()
	if file.load(path) != OK:
		return
	for key: StringName in KEYS:
		var value: Variant = file.get_value(SECTION, key, get(key))
		if typeof(value) == typeof(get(key)):
			set(key, value)


## The share of the window's resolution used by the 3D view.
func get_render_scale(window_height: float) -> float:
	return clampf(render_height / maxf(1.0, window_height), 0.1, 1.0) if render_height > 0 else 1.0


func _apply_render_scale() -> void:
	get_window().scaling_3d_scale = get_render_scale(get_window().size.y)


func _apply_window() -> void:
	if DisplayServer.get_name() == "headless" or CmdArgs.is_automated():
		return
	var is_full: bool = DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN
	if is_full != fullscreen:
		DisplayServer.window_set_mode(
				DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync and not never_wait else DisplayServer.VSYNC_DISABLED)

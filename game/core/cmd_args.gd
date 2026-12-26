extends Node
## Autoload `CmdArgs`: parses the args after `--` and runs scripted, self-quitting runs.
##   --autotest            skip menus, no human input, never capture the mouse
##   --frames=N            quit after N rendered frames
##   --screenshot=PATH     save the viewport as PNG just before quitting (needs --frames)
## Unknown `--key=value` / `--key` args are available through `extra`.

var autotest: bool = false
var frames: int = 0
var screenshot_path: String = ""
var extra: Dictionary[String, String] = {}

var _frame: int = 0
var _finishing: bool = false


func _init() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var key: String = arg.trim_prefix("--").get_slice("=", 0)
		var value: String = arg.substr(arg.find("=") + 1) if arg.contains("=") else ""
		match key:
			"autotest": autotest = true
			"frames": frames = value.to_int()
			"screenshot": screenshot_path = value
			_: extra[key] = value
	if not screenshot_path.is_empty() and frames <= 0:
		frames = 120


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(frames > 0)


func _process(_delta: float) -> void:
	_frame += 1
	if _frame >= frames and not _finishing:
		_finishing = true
		_finish()


func _finish() -> void:
	if not screenshot_path.is_empty():
		if DisplayServer.get_name() == "headless":
			push_warning("CmdArgs: no screenshot in headless mode")
		else:
			await RenderingServer.frame_post_draw
			var path: String = screenshot_path
			if path.is_relative_path():
				path = ProjectSettings.globalize_path("res://").path_join(path)
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			var err: Error = get_viewport().get_texture().get_image().save_png(path)
			print("CmdArgs: screenshot %s -> %s" % [path, error_string(err)])
	get_tree().quit()

class_name MouseCapture
extends RefCounted
## The only code that locks or frees the pointer. Automated and headless runs record the request
## without touching the real pointer, so tests can assert on it.

static var _requested: bool = false


static func set_captured(captured: bool) -> void:
	_requested = captured
	if not _is_simulated():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


static func is_captured() -> bool:
	return _requested if _is_simulated() else Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


static func _is_simulated() -> bool:
	return CmdArgs.is_automated() or DisplayServer.get_name() == "headless"

class_name SandboxClock
extends Node
## Slow motion, freezing and stepping by single physics ticks. Everything is back to normal when it is freed.
## A frozen game is a paused SceneTree. The pause menu uses the same pause and has priority over steps.

signal changed()

const MIN_SCALE: float = 0.01
const MAX_SCALE: float = 8.0

var time_scale: float = 1.0: set = set_time_scale
var frozen: bool = false: set = set_frozen

var _steps: int = 0
## This node let the current tick run.
var _stepping: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -1000 # Decides about a tick before anything else runs in it.


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if frozen:
		get_tree().paused = false


func set_time_scale(value: float) -> void:
	time_scale = clampf(value, MIN_SCALE, MAX_SCALE)
	Engine.time_scale = time_scale
	changed.emit()


func set_frozen(on: bool) -> void:
	if frozen == on:
		return
	frozen = on
	_steps = 0
	_stepping = false
	if is_inside_tree():
		get_tree().paused = on
	changed.emit()


## Runs exactly `ticks` physics ticks and stands still again. Freezes a running game.
func step(ticks: int = 1) -> void:
	frozen = true
	_steps += maxi(0, ticks)


func get_steps_left() -> int:
	return _steps


func _physics_process(_delta: float) -> void:
	if not frozen:
		return
	if _steps <= 0:
		_stepping = false
		get_tree().paused = true # Also after the pause menu has let go.
		return
	if _stepping and get_tree().paused:
		return # The pause menu opened during the steps.
	_steps -= 1
	_stepping = true
	get_tree().paused = false

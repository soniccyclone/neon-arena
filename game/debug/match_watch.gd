class_name MatchWatch
extends Node
## Looks at a running match for a developer. Added by App for these user args (with --autotest):
##   --watch=CAMERA@SEC,CAMERA@SEC,...   screenshots at those match times, then quit
##   --watch-name=PREFIX                 files are docs/shots/PREFIX_CAMERA_SEC.png (default "watch")
##   --stamina=FRACTION                  holds the player's stamina there; below the recovery mark = exhausted
##   --perf=SEC                          frame and tick times over SEC seconds, then quit
## Cameras: fp (the player's view), action (behind a bot in a fight), side (beside a fighting bot),
## and the fixed ones in FIXED.

const CATCH_UP: float = 10.0
const FIXED: Dictionary[String, Array] = {
	"overview": [Vector3(-48, 40, 58), Vector3(0, 0, -2)],
	"street": [Vector3(-11, 5, 14), Vector3(8, 1.5, 2)],
	"plaza": [Vector3(14, 6, 18), Vector3(-6, 1, 0)],
	"harbour": [Vector3(-9, 5, 18), Vector3(10, 1, 30)],
	"cliff": [Vector3(-24, 7, -18), Vector3(6, 2.5, -26)],
	"yard0": [Vector3(-40, 7, 14), Vector3(-48, 1, -6)],
	"yard1": [Vector3(40, 7, 14), Vector3(48, 1, -6)],
}

var _session: MatchSession
var _camera: Camera3D = Camera3D.new()
## [match second, camera name]
var _shots: Array[Array] = []
var _posed: bool = false
var _name: String = "watch"
var _perf_sec: float = 0.0
var _frame_ms: PackedFloat32Array = []
var _gpu_ms: PackedFloat32Array = []
var _tick_ms: PackedFloat32Array = []
var _process_ms: PackedFloat32Array = []
var _last_usec: int = 0
var _drawn_before: int = 0


func _init(session: MatchSession) -> void:
	_session = session


func _ready() -> void:
	_name = CmdArgs.extra.get("watch-name", _name)
	_perf_sec = CmdArgs.extra.get("perf", "0").to_float()
	for spec: String in CmdArgs.extra.get("watch", "").split(",", false):
		_shots.append([spec.get_slice("@", 1).to_float(), spec.get_slice("@", 0)])
	_shots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_camera.fov = 60.0
	_camera.far = 4000.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _process(_delta: float) -> void:
	if Game.state != Game.MatchState.PLAYING:
		return
	if CmdArgs.extra.has("stamina"):
		_hold_stamina(CmdArgs.extra["stamina"].to_float())
	if _perf_sec > 0.0:
		_measure()
	elif not _shots.is_empty() and Game.time_elapsed >= float(_shots[0][0]):
		var shot: Array = _shots[0]
		if not _posed:
			# Fight cameras wait for a fight. The camera takes effect on the next frame.
			_posed = _aim(shot[1]) or Game.time_elapsed > float(shot[0]) + CATCH_UP
		else:
			_posed = false
			_shots.pop_front()
			CmdArgs.save_screenshot("docs/shots/%s_%s_%d.png" % [_name, shot[1], int(shot[0])])
			_show_hud(true)
			_session.controller.camera.make_current()
		if _shots.is_empty():
			get_tree().quit()


func _hold_stamina(fraction: float) -> void:
	var player: Character = _session.player
	player.stamina.value = fraction * player.tuning.stamina_max
	player.stamina.exhausted = player.stamina.value < player.tuning.stamina_recover_min


func _aim(view: String) -> bool:
	if view == "fp":
		_session.controller.camera.make_current()
		return true
	_show_hud(false)
	_camera.make_current()
	if FIXED.has(view):
		_camera.look_at_from_position(FIXED[view][0], FIXED[view][1])
		return true
	for c: Character in Game.characters:
		if not c.alive or not c.intent.fire or c == _session.player:
			continue
		var back: Vector3 = c.global_basis.z
		var from: Vector3 = c.get_eye_position() + back * 3.2 + c.global_basis.x * 0.9 + Vector3.UP * 0.5
		var at: Vector3 = c.get_eye_position() - back * 6.0
		if view == "side":
			from = c.get_eye_position() + c.global_basis.x * 2.6 - back * 1.2
			at = c.get_aim_point()
		if c.has_line_of_sight(from):
			_camera.look_at_from_position(from, at)
			return true
	return false


func _show_hud(shown: bool) -> void:
	_session.controller.hud.visible = shown
	_session.controller.viewmodel.visible = shown
	for child: Node in _session.get_children():
		if child is MatchHud:
			(child as MatchHud).visible = shown


func _measure() -> void:
	var now: int = Time.get_ticks_usec()
	if Game.time_elapsed < 3.0: # Shader compilation and the first spawns.
		_last_usec = now
		_drawn_before = Engine.get_frames_drawn()
		return
	_frame_ms.append((now - _last_usec) / 1000.0)
	_last_usec = now
	_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	_tick_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	if Game.time_elapsed < _perf_sec + 3.0:
		return
	print("PERF %d frames, %d drawn, window %s, draw calls %d, primitives %d, nodes %d" % [_frame_ms.size(),
			Engine.get_frames_drawn() - _drawn_before, DisplayServer.window_get_size(),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	print("PERF frame   %s" % _summary(_frame_ms))
	print("PERF gpu     %s" % _summary(_gpu_ms))
	print("PERF process %s (engine monitor, updated once a second)" % _summary(_process_ms))
	print("PERF physics %s (engine monitor, updated once a second)" % _summary(_tick_ms))
	_perf_sec = 0.0
	get_tree().quit()


static func _summary(values: PackedFloat32Array) -> String:
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	var sum: float = 0.0
	for v: float in sorted:
		sum += v
	var slow: int = maxi(1, sorted.size() / 100)
	var slow_sum: float = 0.0
	for v: float in sorted.slice(sorted.size() - slow):
		slow_sum += v
	return "mean %.2f ms, slowest 1%% average %.2f ms, worst %.2f ms" % [
			sum / sorted.size(), slow_sum / slow, sorted[-1]]

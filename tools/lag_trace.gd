extends SceneTree
## Does one late frame make the next ones late too? A bots-only match of 16 in real time on a pretended slow processor, headless.
##   godot --headless --path . -s tools/lag_trace.gd -- [--slow=4.4] [--frame-ms=11] [--hitch-ms=100] [--limit=N]
##       [--seconds=30] [--map=res://...tscn] [--seed=1]
## Every tick is stretched to `slow` times what it took here, and every frame waits `frame-ms` more, for the drawing that a headless run
## does not do. Every two seconds a frame is held up by `hitch-ms`, like when something is seen for the first time. It prints the frames
## that follow, in ms with the number of ticks in brackets, and how long it took until they were back to normal.
## `limit`: `physics/common/max_physics_steps_per_frame`, to try others.
## The defaults come to the figures of a 4-core low-power laptop processor on battery, before ticket #64.

const HITCH_EVERY_SEC: float = 2.0
const FOLLOWING: int = 9

var _slow: float = 4.4
var _hitch_usec: int = 0
var _tick_began: int = 0
var _ticks: int = 0
var _tick_usec: Array[float] = []
var _frames: Array[float] = []
var _steps: Array[int] = []
## Frames that were held up.
var _hitches: Array[int] = []


class Marker extends Node:
	var called: Callable

	func _physics_process(_delta: float) -> void:
		called.call()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	_slow = args.get("slow", "4.4").to_float()
	_hitch_usec = int(args.get("hitch-ms", "100").to_float() * 1000.0)
	var frame_usec: int = int(args.get("frame-ms", "11").to_float() * 1000.0)
	var seconds: float = args.get("seconds", "30").to_float()
	var map: String = args.get("map", "res://game/maps/arena/arena.tscn")
	if args.has("limit"):
		Engine.max_physics_steps_per_frame = args["limit"].to_int()
	Engine.max_fps = 60
	var game: Node = root.get_node("Game")
	game.config.time_limit_sec = 0.0
	game.config.kill_limit = 0
	root.add_child((load(map) as PackedScene).instantiate())
	var sim: Node3D = (load("res://game/bots/debug/bot_sim.gd") as GDScript).new()
	root.add_child(sim)
	await sim.wait_for_navigation(self)
	sim.base_seed = args.get("seed", "1").to_int()
	sim.start(8)
	_add_marker(-1000, func() -> void: _tick_began = Time.get_ticks_usec())
	_add_marker(1000, _stretch_tick)
	for i: int in 180: # Everybody is on the way.
		await process_frame
	_ticks = 0
	_tick_usec.clear()
	var last: int = Time.get_ticks_usec()
	var began: int = last
	var next_hitch: int = last + int(HITCH_EVERY_SEC * 1e6)
	while last - began < seconds * 1e6:
		var held_up: bool = last >= next_hitch
		if held_up:
			next_hitch = last + int(HITCH_EVERY_SEC * 1e6)
			_hitches.append(_frames.size())
		_wait_until(Time.get_ticks_usec() + frame_usec + (_hitch_usec if held_up else 0))
		await process_frame
		var now: int = Time.get_ticks_usec()
		_frames.append((now - last) / 1000.0)
		_steps.append(_ticks)
		_ticks = 0
		last = now
	_report((last - began) / 1e6)
	quit()


func _add_marker(priority: int, called: Callable) -> void:
	var marker: Marker = Marker.new()
	marker.process_physics_priority = priority
	marker.called = called
	root.add_child(marker)


func _stretch_tick() -> void:
	var spent: int = Time.get_ticks_usec() - _tick_began
	_wait_until(_tick_began + int(spent * _slow))
	_tick_usec.append(spent * _slow / 1000.0)
	_ticks += 1


func _wait_until(usec: int) -> void:
	while Time.get_ticks_usec() < usec:
		pass


func _report(seconds: float) -> void:
	var normal: Array[float] = _frames.duplicate()
	normal.sort()
	var usual: float = normal[normal.size() / 2]
	var slowest: Array[float] = normal.slice(-maxi(1, normal.size() / 100))
	var tick_ms: float = _tick_usec.reduce(func(a: float, b: float) -> float: return a + b) / _tick_usec.size()
	print("at most %d ticks a frame; one tick %.2f ms; %.1f fps, usual frame %.1f ms, slowest 1 %% %.1f ms; the game ran at %.1f %% of its speed" % [
			Engine.max_physics_steps_per_frame, tick_ms, _frames.size() / seconds, usual,
			slowest.reduce(func(a: float, b: float) -> float: return a + b) / slowest.size(),
			100.0 * _tick_usec.size() / Engine.physics_ticks_per_second / seconds])
	var sums: Array[float] = []
	sums.resize(FOLLOWING)
	sums.fill(0.0)
	var recovered: Array[float] = []
	var counted: int = 0
	for at: int in _hitches:
		if at + 40 >= _frames.size():
			continue
		counted += 1
		var row: PackedStringArray = []
		var late: float = 0.0
		var over: int = -1
		for i: int in 40:
			var ms: float = _frames[at + i]
			if i < FOLLOWING:
				row.append("%.0f (%d)" % [ms, _steps[at + i]])
				sums[i] += ms
			if i > 0 and over < 0:
				if ms < usual * 1.35:
					over = i
				else:
					late += ms
		recovered.append(late)
		print("  held up: %s" % "  ".join(row))
	print("  mean:    %s" % "  ".join(sums.map(func(sum: float) -> String: return "%.0f" % (sum / maxi(1, counted)))))
	print("  late frames after the one held up: %.0f ms on average, %.0f ms at worst" % [
			recovered.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / maxi(1, counted), recovered.max() if counted > 0 else 0.0])

class_name PerfRecorder
extends Node
## Measures every match, in release builds too, and costs next to nothing: numbers go into arrays reserved beforehand, nothing is
## written to disk and no text is made while the match runs. `PerfReport` turns `snapshot()` into something to read.
##
## A frame is the time from one call of `_process` here to the next. This node runs first of all in every frame and tick, and marks run at known points after
## it, so that they cut the whole frame into parts that add up to it (`PerfZones`, level MARK):
##   scripts (own, others) | deferred | drawing | outside | ticks (bots, characters, engine)
## What is inside those parts the zones of `Perf` say, in one tick and frame of `Perf.EVERY`, or in all with one of its switches.
## The engine's own monitors of script and physics time cannot do that: they hold the worst value of the last second, and what they
## call process time includes drawing and waiting for the screen.

## Milliseconds per frame. OWN_SCRIPTS to TICK_ENGINE add up to FRAME; the rest are sums or parts of those, or run at the same time.
enum Channel {
	FRAME,
	OWN_SCRIPTS, ## `_process` of the effects, the map, the player's character, viewmodel and HUD.
	OTHER_SCRIPTS, ## `_process` and animation trees of everybody else, pickups, match HUD.
	DEFERRED, ## Between the scripts and drawing: skeleton poses, drawing commands of the HUD, transforms, timers, tweens.
	DRAW, ## The engine's whole drawing call, with the wait for the screen.
	OUTSIDE, ## Input events, sound, a frame limit, the start of the first tick.
	TICK_BOTS, ## Bot brains and the player's input, all ticks of the frame.
	TICK_CHARACTERS, ## The other `_physics_process`: movement, weapons, pickups.
	TICK_ENGINE, ## The physics engine, navigation, and what scripts deferred.
	PHYSICS, ## All of the ticks.
	DRAW_SETUP, ## Part of DRAW: the scene's skeletons, particles and changed objects.
	DRAW_CPU, ## Part of DRAW: culling and handing the view to the graphics driver.
	GPU, ## The graphics card, next to all of the above.
}
const CHANNELS: int = 13
## The first seconds are kept apart: shaders are compiled when something is first seen.
const OPENING_SEC: float = 5.0
const SLICE_SEC: float = 5.0
const MAX_SLICES: int = 360
const SLICE_FIELDS: Array[StringName] = [&"frames", &"ms", &"worst_ms", &"scripts_ms", &"physics_ms", &"draw_ms", &"gpu_ms", &"draw_calls",
		&"ghz", &"clock_samples"]
## Longest frames kept, of the opening and of the rest.
const KEPT: Array[int] = [4, 8]
const MOMENT_FIELDS: Array[StringName] = [&"at", &"frame", &"scripts", &"deferred", &"physics", &"draw", &"outside", &"gpu", &"steps",
		&"draw_calls", &"primitives", &"alive", &"events", &"tick"]
const MAX_STEPS: int = 16
## Frames by their draw calls, this many calls to a row.
const LOAD_STEP: int = 100
const LOAD_ROWS: int = 15

## `run_sec` seconds have been recorded.
signal run_ended()

## What `_describe_session` said when the last match ended.
var session_info: Dictionary = {}
var recording: bool = false
## The saved report of this match, if there is one yet.
var file_path: String = ""
## Stop after this long, 0 = with the match.
var run_sec: float = 0.0
## [the opening, everything after it]
var banks: Array[PerfStats] = [PerfStats.new(CHANNELS), PerfStats.new(CHANNELS)]
## The last frame, by Channel.
var values: PackedFloat64Array = []
var recorded_sec: float = 0.0
var recorded_frames: int = 0
## Not 0: `run_sec` counts ticks of the match, so that every run does the same work however fast the machine is.
var run_ticks: int = 0
var fingerprint: MatchPrint = MatchPrint.new()
var paused_frames: int = 0
var unfocused_frames: int = 0
## Drawn while `UserSettings` had lifted vsync for a net match in the background.
var unwatched_frames: int = 0
## Milliseconds, -1 = not measured.
var launch_ms: float = -1.0
var load_ms: float = -1.0

## 0: the dice of this match were not seeded.
var match_seed: int = 0

var _session: MatchSession
var _markers: Array[Node] = []
var _viewport: RID
var _focused: bool = true
var _load_began: int = -1

## The frame that runs counts: it did not begin in a pause.
var _frame_open: bool = false
var _drawn: bool = false
## Something was drawn in the last frame.
var _draws: bool = false
var _steps: int = 0
var _in_tick: bool = false

var _drawn_frames: int = 0
## Of the frame that has ended.
var _calls: float = 0.0
var _primitives: float = 0.0
var _objects: float = 0.0
var _step_counts: PackedInt32Array = []
## By bank, like `banks`.
var _tick_counts: PackedInt32Array = [0, 0]
var _max_step_hits: int = 0
var _slices: PackedFloat64Array = []
var _moments: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
var _shortest_kept: PackedFloat64Array = [0.0, 0.0]
var _events: PerfEvents = PerfEvents.new()
var _seen: FirstSeen
## What had just happened, by slow frame kept.
var _slow_notes: Dictionary[int, Dictionary] = {}
## The switches of `Perf` that this match began with, or has now.
var _switches: int = 0
var _traced: bool = false
var _trace_from: float = 0.0
var _load_frames: PackedInt32Array = []
var _load_sums: PackedFloat64Array = []
## Sum and peak of draw calls, primitives and objects.
var _view_sums: PackedFloat64Array = [0.0, 0.0, 0.0]
var _view_peaks: PackedFloat64Array = [0.0, 0.0, 0.0]
## How frames were paced: [while played in, while unwatched]. Looked at during the match, because afterwards it may be another.
var _vsync_modes: PackedInt32Array = [0, 0]
var _frame_limits: PackedInt32Array = [0, 0]
## The connection may be gone before the match is described.
var _net_mode: Net.Mode = Net.Mode.OFF
var _players_peak: int = 0
# Looked at once a second.
var _next_sample: float = 0.0
var _samples: int = 0
var _alive: int = 0
var _alive_sum: float = 0.0
var _third_person_samples: int = 0
var _nodes_peak: float = 0.0
var _video_peak: float = 0.0
var _texture_peak: float = 0.0
var _navigation_sum: float = 0.0
## The clock of the game's core in GHz (`PerfHardware.read_clock`): sum, lowest, highest.
var _clock: PackedFloat64Array = [0.0, 0.0, 0.0]
var _clock_samples: int = 0
## Whether the machine was plugged in, looked at once for every SLICE_SEC: 1, 0, or -1 where the system does not say.
var _plugged: PackedInt32Array = []
## Objects of the engine: how many there were at the first look and at the last one, and the count of all that were ever made (`_count_made`).
var _object_counts: PackedInt64Array = [0, 0]
var _objects_made: PackedInt64Array = [0, 0]
var _sampled_at: PackedFloat64Array = [0.0, 0.0]
## Draw calls of the 3D view, its shadows and the 2D layer.
var _split_sums: PackedFloat64Array = [0.0, 0.0, 0.0]


## Ends the part of the frame or tick that runs, and begins `zone`. `NeonPerfMark` is the same in C++, for all but DEFERRED, which has more to do.
class Mark extends Node:
	var zone: PerfZones.Id
	var recorder: PerfRecorder

	func _init(of: PerfRecorder, begins: PerfZones.Id, priority: int, in_ticks: bool) -> void:
		recorder = of
		zone = begins
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = priority
		process_physics_priority = priority
		ready.connect(func() -> void:
			set_process(not in_ticks)
			set_physics_process(in_ticks))

	func _process(_delta: float) -> void:
		Perf.core.cut(1, zone)
		if zone == PerfZones.Id.DEFERRED:
			recorder._end_deferred.call_deferred()
			recorder._look_for_new()

	func _physics_process(_delta: float) -> void:
		if recorder._in_tick:
			Perf.core.cut(2, zone)


func _init() -> void:
	name = "PerfRecorder"
	values.resize(CHANNELS)
	_step_counts.resize(MAX_STEPS + 1)
	_slices.resize(MAX_SLICES * SLICE_FIELDS.size())
	for bank: int in 2:
		_moments[bank].resize(KEPT[bank] * MOMENT_FIELDS.size())
	_load_frames.resize(LOAD_ROWS)
	_load_sums.resize(LOAD_ROWS * 3)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -(1 << 31)
	process_physics_priority = -(1 << 31)
	_viewport = get_viewport().get_viewport_rid()
	_set_active(false)


func _exit_tree() -> void:
	stop()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT: _focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN: _focused = true


## The first menu is on the screen. Counted from the start of the engine.
func mark_launched() -> void:
	if launch_ms < 0.0:
		launch_ms = Time.get_ticks_usec() / 1000.0


## The player has asked for a match; the time until its first frame is the loading time.
func mark_loading() -> void:
	_load_began = Time.get_ticks_usec()


## Forgets the last match and records this one, from its next frame on.
func start(session: MatchSession) -> void:
	stop()
	_session = session
	for bank: PerfStats in banks:
		bank.clear()
	_slices.fill(0.0)
	_moments[0].fill(0.0)
	_moments[1].fill(0.0)
	_shortest_kept.fill(0.0)
	_load_sums.fill(0.0)
	_view_sums.fill(0.0)
	_view_peaks.fill(0.0)
	_split_sums.fill(0.0)
	_clock.fill(0.0)
	_plugged.clear()
	_step_counts.fill(0)
	_tick_counts.fill(0)
	_load_frames.fill(0)
	_events.clear()
	_slow_notes.clear()
	_seen = null
	_traced = false
	_trace_from = Perf.trace_from
	fingerprint = MatchPrint.new()
	file_path = ""
	recorded_sec = 0.0
	recorded_frames = 0
	_next_sample = 0.0
	load_ms = -1.0
	_nodes_peak = 0.0
	_video_peak = 0.0
	_texture_peak = 0.0
	_navigation_sum = 0.0
	_alive_sum = 0.0
	for counter: StringName in [&"paused_frames", &"unfocused_frames", &"unwatched_frames", &"_players_peak", &"_drawn_frames", &"_max_step_hits", &"_samples", &"_alive", &"_clock_samples",
			&"_third_person_samples"]:
		set(counter, 0)
	_net_mode = Net.mode
	match_seed = session.seed_value if session != null else 0
	_frame_open = false
	_draws = false
	_steps = 0
	_in_tick = false
	Perf.prepare()
	_add_markers()
	for c: Character in Game.characters:
		_events.watch(c)
	Game.character_registered.connect(_events.watch)
	Net.player_joined.connect(_on_player_joined)
	RenderingServer.frame_pre_draw.connect(_on_draw_began)
	RenderingServer.frame_post_draw.connect(_on_draw_ended)
	RenderingServer.viewport_set_measure_render_time(_viewport, true)
	recording = true
	_switches = -1
	_apply_switches()
	Perf.core.start()
	Perf.recording = true
	_set_active(true)


func stop() -> void:
	if not recording:
		return
	recording = false
	Perf.recording = false
	Perf.counting = false
	Perf.on = false
	Perf.deep = false
	Perf.asks = false
	Perf.core.stop()
	_set_active(false)
	session_info = _describe_session()
	RenderingServer.viewport_set_measure_render_time(_viewport, false)
	RenderingServer.frame_pre_draw.disconnect(_on_draw_began)
	RenderingServer.frame_post_draw.disconnect(_on_draw_ended)
	Game.character_registered.disconnect(_events.watch)
	Net.player_joined.disconnect(_on_player_joined)
	for c: Character in Game.characters:
		_events.unwatch(c)
	for marker: Node in _markers:
		if is_instance_valid(marker):
			marker.queue_free()
	_markers.clear()
	_session = null


## In the last frame.
func get_draw_calls() -> float:
	return _calls


func has_data() -> bool:
	return recorded_frames > 0


func _set_active(on: bool) -> void:
	set_process(on)
	set_physics_process(on)


func _add_markers() -> void:
	const LAST: int = (1 << 31) - 1
	var player: Node = _make_mark(PerfZones.Id.PLAYER, 0, false)
	var hud: Node = _make_mark(PerfZones.Id.HUD, 0, false)
	var others: Node = _make_mark(PerfZones.Id.OTHERS, 0, false)
	var last: Node = Mark.new(self, PerfZones.Id.DEFERRED, LAST, false)
	var last_of_tick: Node = _make_mark(PerfZones.Id.T_NAVIGATION, LAST, true)
	# Nodes of the same priority run in the order of the tree: these stand right before what they are to begin.
	var world: Node = _make_mark(PerfZones.Id.T_WORLD, 0, true)
	if _session != null:
		_session.add_child(world) # After the autoloads, which hold the pools of sounds and sparks.
		_session.move_child(world, 0)
		_session.add_child(others)
		if _session.player != null:
			_session.move_child(others, _session.player.get_index() + 1)
			_session.player.add_child(player)
			_session.player.move_child(player, _session.controller.get_index())
			_session.controller.add_child(hud)
			_session.controller.move_child(hud, _session.controller.hud.get_index())
			_markers = [player, hud, others, world]
		else:
			_markers = [others, world]
	# Brains and the player's input have -5 and less, characters 0, a net match sends at 100.
	var ours: Array[Node] = [_make_mark(PerfZones.Id.AVATARS, InView.AFTER_CAMERA, false), _make_mark(PerfZones.Id.ANIMATION, InView.AFTER_CAMERA + 1, false), last,
			_make_mark(PerfZones.Id.T_BOTS, -11, true), _make_mark(PerfZones.Id.T_POOLS if _session != null else PerfZones.Id.T_WORLD, -1, true), _make_mark(PerfZones.Id.T_SEND, 99, true), last_of_tick]
	for mark: Node in ours:
		add_child(mark)
		_markers.append(mark)


func _make_mark(begins: PerfZones.Id, priority: int, in_ticks: bool) -> Node:
	var mark: Node = Native.make_node(&"NeonPerfMark") if Perf.has_ring() else null
	if mark == null:
		return Mark.new(self, begins, priority, in_ticks)
	mark.set_up(begins, in_ticks)
	mark.process_mode = Node.PROCESS_MODE_ALWAYS
	mark.process_priority = priority
	mark.process_physics_priority = priority
	return mark


## The switches of `Perf`, between two frames.
func _apply_switches() -> void:
	if Perf.switches == _switches:
		return
	if _switches >= 0 and Perf.has(Perf.Switch.TRACE) != (_switches & Perf.Switch.TRACE != 0): # By the console: from now on, or no more.
		_traced = false
		_trace_from = recorded_sec
		Perf.core.end_trace()
	_switches = Perf.switches
	Perf.core.set_switches(_switches, Perf.slow_frame_ms, Perf.slow_tick_ms)
	_events.marking = Perf.has_ring() and _switches & (Perf.Switch.SLOW | Perf.Switch.TRACE) != 0
	if _events.marking and _seen == null and _session != null and _session.level != null:
		_seen = FirstSeen.new(_session.level)


## Whether zones are timed in this tick or frame.
func _choose_zones(number: int) -> void:
	var timed: bool = _switches != 0 or number % Perf.EVERY == 0
	if timed == Perf.on and (not timed or (Perf.deep == Perf.has(Perf.Switch.DETAIL) and Perf.asks == Perf.has(Perf.Switch.QUERIES))):
		return
	Perf.on = timed
	Perf.counting = timed
	Perf.deep = timed and _switches & Perf.Switch.DETAIL != 0
	Perf.asks = timed and _switches & Perf.Switch.QUERIES != 0


# --- Every tick and frame -----------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if get_tree().paused:
		return
	if _steps == 0:
		Perf.core.waited(PerfZones.Id.OUTSIDE, PerfZones.Id.WAITING)
	Perf.core.begin_tick(PerfZones.Id.T_NET)
	_steps += 1
	_in_tick = true
	_choose_zones(Engine.get_physics_frames())
	Perf.core.set_sampled(Perf.on, Perf.deep, Perf.asks)
	_end_navigation.call_deferred()
	if Game.state == Game.MatchState.PLAYING:
		fingerprint.add()


## What was put off in the tick runs before the physics engine's step, and this with it.
func _end_navigation() -> void:
	if _in_tick:
		Perf.core.cut(2, PerfZones.Id.T_PHYSICS)
		_in_tick = false


## The same in a frame: skeletons and the drawing of the HUD have been put off before this.
func _end_deferred() -> void:
	if not recording:
		return
	Perf.core.cut(1, PerfZones.Id.SETTLE if _draws else PerfZones.Id.OUTSIDE)
	if not _draws:
		Perf.core.work_from_here()


func _on_draw_began() -> void:
	Perf.core.cut(1, PerfZones.Id.DRAW)
	Perf.core.work_from_here()
	_drawn = true


func _on_draw_ended() -> void:
	Perf.core.waited(PerfZones.Id.DRAW, PerfZones.Id.WAITING)
	# These two are about a frame or two ago.
	Perf.core.put(PerfZones.Id.DRAW, PerfZones.Id.SETUP, RenderingServer.get_frame_setup_time_cpu() * 1000.0)
	Perf.core.put(PerfZones.Id.DRAW, PerfZones.Id.DRIVER, RenderingServer.viewport_get_measured_render_time_cpu(_viewport) * 1000.0)
	Perf.core.cut(1, PerfZones.Id.OUTSIDE)
	Perf.core.work_from_here()


func _process(_delta: float) -> void:
	if _steps == 0:
		Perf.core.waited(PerfZones.Id.OUTSIDE, PerfZones.Id.WAITING)
	var paused: bool = get_tree().paused
	var counts: bool = _frame_open and not paused
	if counts:
		_calls = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_primitives = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_objects = Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var told: PackedFloat64Array = Perf.core.end_frame(not counts)
	Perf.core.cut(1, PerfZones.Id.RECORDER)
	_in_tick = false
	if counts:
		_measure(told)
		_record()
		if _load_began >= 0: # The first frame is drawn, with its shaders.
			load_ms = (Time.get_ticks_usec() - _load_began) / 1000.0
			_load_began = -1
	elif paused:
		paused_frames += 1
	_frame_open = not paused
	_steps = 0
	_drawn = false
	_apply_switches()
	_choose_zones(Engine.get_process_frames())
	Perf.core.set_sampled(Perf.on, Perf.deep, Perf.asks)
	_end_run()
	Perf.core.cut(1, PerfZones.Id.EFFECTS)


func _end_run() -> void:
	if (run_ticks > 0 and fingerprint.ticks >= run_ticks) or (run_sec > 0.0 and recorded_sec >= run_sec):
		run_sec = 0.0
		run_ticks = 0
		run_ended.emit.call_deferred()


## Fills `values` for the frame that has ended, from what the core says its marks took.
func _measure(told: PackedFloat64Array) -> void:
	for channel: int in told.size():
		values[channel] = told[channel]
	if _drawn:
		_drawn_frames += 1
	_draws = _drawn
	# These three are about a frame or two ago.
	values[Channel.DRAW_SETUP] = RenderingServer.get_frame_setup_time_cpu()
	values[Channel.DRAW_CPU] = RenderingServer.viewport_get_measured_render_time_cpu(_viewport)
	values[Channel.GPU] = RenderingServer.viewport_get_measured_render_time_gpu(_viewport)


func _record() -> void:
	var ms: float = values[Channel.FRAME]
	var bank: int = 0 if recorded_sec < OPENING_SEC else 1
	if bank == 1 and banks[1].frames == 0:
		Perf.core.clear_stats() # The zones, too, are those of the match after its opening.
	banks[bank].add(values)
	recorded_frames += 1
	_step_counts[mini(_steps, MAX_STEPS)] += 1
	_tick_counts[bank] += _steps
	if _steps >= Engine.max_physics_steps_per_frame:
		_max_step_hits += 1
	if not _focused:
		unfocused_frames += 1
	if UserSettings.is_unwatched():
		unwatched_frames += 1

	var calls: float = _calls
	var primitives: float = _primitives
	var objects: float = _objects
	_view_sums[0] += calls
	_view_sums[1] += primitives
	_view_sums[2] += objects
	_view_peaks[0] = maxf(_view_peaks[0], calls)
	_view_peaks[1] = maxf(_view_peaks[1], primitives)
	_view_peaks[2] = maxf(_view_peaks[2], objects)
	var row: int = mini(int(calls) / LOAD_STEP, LOAD_ROWS - 1)
	_load_frames[row] += 1
	_load_sums[row * 3] += ms
	_load_sums[row * 3 + 1] += values[Channel.DRAW_SETUP] + values[Channel.DRAW_CPU]
	_load_sums[row * 3 + 2] += values[Channel.GPU]

	var slice: int = int(recorded_sec / SLICE_SEC)
	if slice < MAX_SLICES:
		var at: int = slice * SLICE_FIELDS.size()
		_slices[at] += 1.0
		_slices[at + 1] += ms
		_slices[at + 2] = maxf(_slices[at + 2], ms)
		_slices[at + 3] += values[Channel.OWN_SCRIPTS] + values[Channel.OTHER_SCRIPTS] + values[Channel.DEFERRED]
		_slices[at + 4] += values[Channel.PHYSICS]
		_slices[at + 5] += values[Channel.DRAW]
		_slices[at + 6] += values[Channel.GPU]
		_slices[at + 7] += calls

	if recorded_sec >= _next_sample:
		_next_sample = recorded_sec + 1.0
		_sample()
	if ms > _shortest_kept[bank]:
		_keep_moment(bank, calls, primitives)
	recorded_sec += ms * 0.001
	if _events.marking:
		_look_closer()


## Slow frames and the trace.
func _look_closer() -> void:
	var slot: int = Perf.core.take_slow()
	if slot >= 0:
		_slow_notes[slot] = {"at": recorded_sec, "bits": _events.get_bits(_steps), "firsts": _events.get_firsts(Engine.get_physics_frames(), _steps),
				"gpu": values[Channel.GPU], "draw_calls": _calls}
	if _switches & Perf.Switch.TRACE:
		if not _traced and recorded_sec >= _trace_from:
			_traced = true
			Perf.core.begin_trace(Perf.TRACE_ZONES)
		elif _traced and recorded_sec >= _trace_from + Perf.trace_sec:
			Perf.core.end_trace()


## Takes the place of the shortest of the frames kept.
func _keep_moment(bank: int, calls: float, primitives: float) -> void:
	var kept: PackedFloat64Array = _moments[bank]
	var fields: int = MOMENT_FIELDS.size()
	var shortest: int = 0
	for i: int in KEPT[bank]:
		if kept[i * fields + 1] < kept[shortest * fields + 1]:
			shortest = i
	_count_alive()
	var at: int = shortest * fields
	kept[at] = recorded_sec
	kept[at + 1] = values[Channel.FRAME]
	kept[at + 2] = values[Channel.OWN_SCRIPTS] + values[Channel.OTHER_SCRIPTS]
	kept[at + 3] = values[Channel.DEFERRED]
	kept[at + 4] = values[Channel.PHYSICS]
	kept[at + 5] = values[Channel.DRAW]
	kept[at + 6] = values[Channel.OUTSIDE]
	kept[at + 7] = values[Channel.GPU]
	kept[at + 8] = _steps
	kept[at + 9] = calls
	kept[at + 10] = primitives
	kept[at + 11] = _alive
	kept[at + 12] = _events.get_bits(_steps)
	kept[at + 13] = Engine.get_physics_frames()
	_moments[bank] = kept
	var least: float = INF
	for i: int in KEPT[bank]:
		least = minf(least, kept[i * fields + 1])
	_shortest_kept[bank] = least


func _sample() -> void:
	_samples += 1
	var pacing: int = int(UserSettings.is_unwatched())
	_vsync_modes[pacing] = DisplayServer.window_get_vsync_mode()
	_frame_limits[pacing] = Engine.max_fps
	_players_peak = maxi(_players_peak, Net.count_people())
	_count_alive()
	_alive_sum += _alive
	if _session != null and _session.controller != null and _session.controller.third_person:
		_third_person_samples += 1
	_nodes_peak = maxf(_nodes_peak, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_video_peak = maxf(_video_peak, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	_texture_peak = maxf(_texture_peak, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	_sample_clock(PerfHardware.read_clock())
	if int(recorded_sec / SLICE_SEC) >= _plugged.size() and _plugged.size() < MAX_SLICES:
		_plugged.append(PerfHardware.read_plugged())
	var look: int = 0 if _samples == 1 else 1
	_object_counts[look] = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	_objects_made[look] = _count_made()
	_sampled_at[look] = recorded_sec
	_navigation_sum += Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0
	for type: int in 3: # VIEWPORT_RENDER_INFO_TYPE_VISIBLE, _SHADOW, _CANVAS
		_split_sums[type] += RenderingServer.viewport_get_render_info(_viewport, type as RenderingServer.ViewportRenderInfoType,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)


## 0: the system does not say.
func _sample_clock(ghz: float) -> void:
	if ghz <= 0.0:
		return
	_clock[0] += ghz
	_clock[1] = ghz if _clock_samples == 0 else minf(_clock[1], ghz)
	_clock[2] = maxf(_clock[2], ghz)
	_clock_samples += 1
	var slice: int = int(recorded_sec / SLICE_SEC)
	if slice < MAX_SLICES:
		_slices[slice * SLICE_FIELDS.size() + 8] += ghz
		_slices[slice * SLICE_FIELDS.size() + 9] += 1.0


## All objects ever made. The engine numbers them, and the number is in the upper bits of the id (core/object/object_id.h); no monitor tells, release or not.
static func _count_made() -> int:
	return (RefCounted.new().get_instance_id() >> 24) & 0x7fffffffff


func _count_alive() -> void:
	_alive = 0
	for c: Character in Game.characters:
		if c.alive:
			_alive += 1


func _on_player_joined(_info: PlayerInfo) -> void:
	_events.note(PerfEvents.Event.JOINED)


## What comes into the picture for the first time in this match. After the camera has moved.
func _look_for_new() -> void:
	if _seen != null:
		for what: String in _seen.look(get_viewport()):
			_events.note_first(StringName("seen: " + what))


# --- Afterwards ---------------------------------------------------------------------------------

## Everything about the match as plain numbers and text, for `PerfReport`. May be called while it runs.
func snapshot() -> Dictionary:
	var info: Dictionary = _describe_session() if recording else session_info
	var all_frames: int = banks[0].frames + banks[1].frames
	# A run too short to get past the opening is reported with what there is.
	var main: PerfStats = banks[1] if banks[1].frames > 0 else banks[0]
	var ticks: int = 0
	for steps: int in _step_counts.size():
		ticks += steps * _step_counts[steps]
	var samples: float = maxf(1.0, _samples)
	var pacing: int = 1 if unwatched_frames * 2 > all_frames else 0
	var tree: PerfTree = PerfTree.new(Perf.core)
	return {
		"match": info,
		"recorded_sec": recorded_sec,
		"paused_frames": paused_frames,
		"unfocused_frames": unfocused_frames,
		"launch_ms": launch_ms,
		"load_ms": load_ms,
		"drawn": _drawn_frames > 0,
		"main": _summarise(main),
		"opening": _summarise(banks[0]),
		"channels": _summarise_channels(main),
		"steps": Array(_step_counts),
		"max_fps": _frame_limits[pacing],
		"vsync_mode": _vsync_modes[pacing],
		"unwatched_frames": unwatched_frames,
		"max_steps": Engine.max_physics_steps_per_frame,
		"max_step_hits": _max_step_hits,
		"ticks": ticks,
		"zones": tree.rows, "zone_scopes": {"ticks": tree.ticks, "sampled_ticks": tree.sampled_ticks, "frames": tree.frames, "sampled_frames": tree.sampled_frames},
		"tick_unnamed": tree.tick_unnamed, "frame_unnamed": tree.frame_unnamed,
		"counters": PerfCosts.get_counters(tree, float(Engine.physics_ticks_per_second)),
		"overhead": PerfCosts.get_overhead(tree),
		"slow": _get_slow(),
		"run": {"label": Perf.label, "seed": match_seed, "fingerprint": fingerprint.get_text(), "fingerprint_steps": Array(fingerprint.steps),
				"levels": "coarse" + "".join(Array(Perf.get_switch_names()).map(func(n: String) -> String: return ", " + n))},
		"plugged": Array(_plugged),
		"object_count": _object_counts[1], "objects_made_per_sec": (_objects_made[1] - _objects_made[0]) / maxf(1.0, _sampled_at[1] - _sampled_at[0]),
		"objects_grown": _object_counts[1] - _object_counts[0],
		"speed": _get_speed(1 if main == banks[1] else 0),
		"tick_rate": Engine.physics_ticks_per_second,
		"draw_calls": _view(0, all_frames), "primitives": _view(1, all_frames), "objects": _view(2, all_frames),
		"calls_3d": _split_sums[0] / samples, "calls_shadow": _split_sums[1] / samples, "calls_2d": _split_sums[2] / samples,
		"alive": _alive_sum / samples,
		"navigation_ms": _navigation_sum / samples,
		"clock": {"samples": _clock_samples, "mean": _clock[0] / maxi(1, _clock_samples), "lowest": _clock[1], "highest": _clock[2]},
		"nodes": _nodes_peak, "video_bytes": _video_peak, "texture_bytes": _texture_peak,
		"static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"by_load": _get_load_rows(),
		"timeline": _get_timeline(),
		"moments": _get_moments(1), "opening_moments": _get_moments(0),
	}


func _describe_session() -> Dictionary:
	var role: String = "none, played alone"
	if _net_mode != Net.Mode.OFF:
		role = "%s, players at most: %d" % ["host" if _net_mode == Net.Mode.HOST else "client", maxi(_players_peak, Net.count_people())]
	return {
		"map": String(Game.config.map),
		"kind": "sandbox" if _session is SandboxSession else "match",
		"difficulty": MatchConfig.Difficulty.find_key(Game.config.difficulty),
		"characters": Game.characters.size(),
		"bots": _session._bots.size() if is_instance_valid(_session) else 0,
		"played_by_bot": CmdArgs.autotest,
		"third_person_share": _third_person_samples / maxf(1.0, _samples),
		"net": role,
	}


## Ticks that ran, as a share of those that were due: below 1 the game ran slower than real time.
func _get_speed(bank: int) -> float:
	var due: float = banks[bank].get_sum(Channel.FRAME) / 1000.0 * Engine.physics_ticks_per_second
	return minf(1.0, _tick_counts[bank] / maxf(1.0, due))


func _view(index: int, frames: int) -> Dictionary:
	return {"mean": _view_sums[index] / maxi(1, frames), "peak": _view_peaks[index]}


func _summarise(stats: PerfStats) -> Dictionary:
	var sum: float = stats.get_sum(Channel.FRAME)
	return {
		"frames": stats.frames,
		"seconds": sum / 1000.0,
		"fps": 1000.0 * stats.frames / sum if sum > 0.0 else 0.0,
		"low_1": _to_fps(stats.get_slowest_mean(Channel.FRAME, 0.01)),
		"low_01": _to_fps(stats.get_slowest_mean(Channel.FRAME, 0.001)),
		"median": stats.get_percentile(Channel.FRAME, 0.5),
		"p95": stats.get_percentile(Channel.FRAME, 0.95),
		"p99": stats.get_percentile(Channel.FRAME, 0.99),
		"worst": stats.get_worst(Channel.FRAME),
		"above": {"16.7": stats.count_above(Channel.FRAME, 16.7), "33.3": stats.count_above(Channel.FRAME, 33.3),
				"50": stats.count_above(Channel.FRAME, 50.0)},
		"histogram": _get_histogram(stats),
	}


## Frames by time: [up to this many ms, frames]. The last row has no end (0).
func _get_histogram(stats: PerfStats) -> Array[Array]:
	var rows: Array[Array] = []
	var above: int = stats.frames
	for edge: float in [4.0, 8.0, 12.0, 16.0, 18.0, 22.0, 28.0, 35.0, 50.0, 100.0]:
		var left: int = stats.count_above(Channel.FRAME, edge)
		rows.append([edge, above - left])
		above = left
	rows.append([0.0, above])
	return rows


static func _to_fps(ms: float) -> float:
	return 1000.0 / ms if ms > 0.0 else 0.0


func _summarise_channels(stats: PerfStats) -> Dictionary:
	var rows: Dictionary = {}
	for channel: int in CHANNELS:
		rows[(Channel.find_key(channel) as String).to_lower()] = {"mean": stats.get_mean(channel),
				"p95": stats.get_percentile(channel, 0.95), "worst": stats.get_worst(channel)}
	return rows


func _get_load_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row: int in LOAD_ROWS:
		var frames: int = _load_frames[row]
		if frames > 0:
			rows.append({"from": row * LOAD_STEP, "frames": frames, "ms": _load_sums[row * 3] / frames,
					"draw_cpu_ms": _load_sums[row * 3 + 1] / frames, "gpu_ms": _load_sums[row * 3 + 2] / frames})
	return rows


## One row for every `SLICE_SEC`: SLICE_FIELDS, times and draw calls as averages per frame.
func _get_timeline() -> Array[Array]:
	var rows: Array[Array] = []
	var fields: int = SLICE_FIELDS.size()
	for slice: int in mini(ceili(recorded_sec / SLICE_SEC), MAX_SLICES):
		var frames: float = _slices[slice * fields]
		var row: Array = [int(frames)]
		for field: int in range(1, fields - 2):
			var value: float = _slices[slice * fields + field]
			row.append(value if SLICE_FIELDS[field] == &"worst_ms" else value / maxf(1.0, frames))
		row.append(_slices[slice * fields + 8] / maxf(1.0, _slices[slice * fields + 9]))
		rows.append(row)
	if not rows.is_empty() and rows[-1][0] == 0: # The last frame ended just as the next slice began.
		rows.pop_back()
	return rows


## The longest first.
func _get_moments(bank: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var fields: int = MOMENT_FIELDS.size()
	for i: int in KEPT[bank]:
		if _moments[bank][i * fields + 1] <= 0.0:
			continue
		var row: Dictionary = {}
		for field: int in fields:
			row[String(MOMENT_FIELDS[field])] = _moments[bank][i * fields + field]
		row["firsts"] = _events.get_firsts(int(row.tick), int(row.steps))
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.frame > b.frame)
	return rows


## The kept slow frames with their trees, the longest first. `slot`: the number that `Perf.core.make_trace` wants.
func _get_slow() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	if not Perf.has_ring():
		return all
	var nodes: Array = Perf.core.get_nodes()
	var kept: Array[Dictionary] = Perf.core.get_slow()
	for slot: int in kept.size():
		var one: Dictionary = kept[slot].duplicate()
		one["slot"] = slot
		one["ms"] = one.frames[-1].ms
		for frame: Dictionary in one.frames:
			frame["places"] = PerfReportZones.to_tree(frame.places, nodes)
		one.merge(_slow_notes.get(slot, {"at": 0.0, "bits": 0, "firsts": [], "gpu": 0.0, "draw_calls": 0.0}))
		all.append(one)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms)
	return all


## What lies beside a saved report: the slow frames and the trace for a trace viewer, the table of all frames. Returns the endings of those there are.
func store_beside(report: PerfReport) -> PackedStringArray:
	var stored: PackedStringArray = []
	if not Perf.has_ring():
		return stored
	if not (report.data.slow as Array).is_empty():
		report.store("_slow.json", Perf.core.make_trace(-2, _events.marks, _events.marks_at))
		stored.append("_slow.json")
	if Perf.core.get_trace_size() > 0:
		report.store("_trace.json", Perf.core.make_trace(-1, _events.marks, _events.marks_at))
		stored.append("_trace.json")
	if Perf.has(Perf.Switch.TABLE):
		report.store("_frames.tsv", Perf.core.make_table())
		stored.append("_frames.tsv")
	return stored

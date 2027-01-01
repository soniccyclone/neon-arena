class_name PerfRecorder
extends Node
## Measures a match from `start` to `stop`; without that nothing here runs. This script only begins and ends it and looks round once a second. What is due in every
## tick and frame a node in C++ does (`NeonPerfPump`), and what it writes down a thread of its own adds up (native/src/neon_perf.h). Nothing is written to disk
## and no text is made while the match runs. `PerfReport` turns `snapshot()` into something to read.
##
## A frame is the time from one `_process` of the pump to the next. The pump runs first of all in every frame and tick, and marks run at known points after
## it, so that they cut the whole frame into parts that add up to it (`PerfZones`, level MARK):
##   scripts (own, others) | deferred | drawing | outside | ticks (bots, characters, engine)
## What is inside those parts the zones of `Perf` say, in one tick and frame of `Perf.EVERY`, or in all with one of its switches.
## The engine's own monitors of script and physics time cannot do that: they hold the worst value of the last second, and what they
## call process time includes drawing and waiting for the screen.
##
## A build without the instrumentation (`Perf.is_available`) can only be timed frame by frame: `is_basic`, and the report says what it lacks.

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

## What the helper thread is told, once or whenever it changes. The same list is `NeonPerfFeed::Told`.
enum Told { SWITCHES, SLOW_FRAME_MS, SLOW_TICK_MS, TRACE_FROM, TRACE_SEC, TRACE_MOST, FOCUSED, UNWATCHED, ALIVE, MAX_STEPS }

## `run_sec` seconds have been recorded.
signal run_ended()

## What `_describe_session` said when the last match ended.
var session_info: Dictionary = {}
var recording: bool = false
## Frames only: there is no instrumentation in this build.
var is_basic: bool = false
## The saved report of this match, if there is one yet.
var file_path: String = ""
## Stop after this long, 0 = with the match.
var run_sec: float = 0.0
## Not 0: `run_sec` counts ticks of the match, so that every run does the same work however fast the machine is.
var run_ticks: int = 0
var recorded_sec: float:
	get: return _pump.get_recorded_sec() if _pump != null else recorded_sec
var recorded_frames: int:
	get: return _pump.get_recorded_frames() if _pump != null else recorded_frames
## How far the match was when this began.
var began_sec: float = 0.0
var fingerprint: MatchPrint = MatchPrint.new()
## Milliseconds, -1 = not measured.
var launch_ms: float = -1.0
var load_ms: float = -1.0
## 0: the dice of this match were not seeded.
var match_seed: int = 0

var _session: MatchSession
## `NeonPerfPump`, while it records.
var _pump: Node = null
var _markers: Array[Node] = []
var _viewport: RID
var _focused: bool = true
var _load_began: int = -1
var _events: PerfEvents = PerfEvents.new()
var _seen: FirstSeen
## How frames were paced: [while played in, while unwatched]. Looked at during the match, because afterwards it may be another.
var _vsync_modes: PackedInt32Array = [0, 0]
var _frame_limits: PackedInt32Array = [0, 0]
## The connection may be gone before the match is described.
var _net_mode: Net.Mode = Net.Mode.OFF
var _players_peak: int = 0
# Looked at once a second.
var _samples: int = 0
var _alive_sum: float = 0.0
var _third_person_samples: int = 0
var _nodes_peak: float = 0.0
var _video_peak: float = 0.0
var _texture_peak: float = 0.0
var _navigation_sum: float = 0.0
## Objects of the engine: how many there were at the first look and at the last one, and the count of all that were ever made (`_count_made`).
var _object_counts: PackedInt64Array = [0, 0]
var _objects_made: PackedInt64Array = [0, 0]
var _sampled_at: PackedFloat64Array = [0.0, 0.0]
## Draw calls of the 3D view, its shadows and the 2D layer.
var _split_sums: PackedFloat64Array = [0.0, 0.0, 0.0]
var _basic: PerfBasic


func _init() -> void:
	name = "PerfRecorder"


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
		_: return
	if _pump != null:
		_tell_focus.call_deferred() # `UserSettings` hears of it too, maybe later.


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
	_split_sums.fill(0.0)
	_events.clear()
	_seen = null
	_basic = null
	fingerprint = MatchPrint.new()
	file_path = ""
	recorded_sec = 0.0
	recorded_frames = 0
	began_sec = 0.0
	load_ms = -1.0
	_nodes_peak = 0.0
	_video_peak = 0.0
	_texture_peak = 0.0
	_navigation_sum = 0.0
	_alive_sum = 0.0
	_players_peak = 0
	_samples = 0
	_third_person_samples = 0
	_net_mode = Net.mode
	match_seed = session.seed_value if session != null else 0
	Perf.prepare()
	is_basic = not Perf.is_available()
	RenderingServer.viewport_set_measure_render_time(_viewport, true)
	recording = true
	if is_basic:
		_basic = PerfBasic.new(_viewport)
		_set_active(true)
		return
	Perf.core.start()
	Perf.recording = true
	_tell_all()
	_add_nodes()
	for c: Character in Game.characters:
		_events.watch(c)
	Game.character_registered.connect(_events.watch)
	Net.player_joined.connect(_on_player_joined)
	RenderingServer.frame_pre_draw.connect(_pump.on_draw_began)
	RenderingServer.frame_post_draw.connect(_pump.on_draw_ended)


func stop() -> void:
	if not recording:
		return
	recording = false
	session_info = _describe_session()
	RenderingServer.viewport_set_measure_render_time(_viewport, false)
	_set_active(false)
	if is_basic:
		_session = null
		return
	Perf.recording = false
	Perf.choose(false, false, false)
	Perf.core.stop()
	Game.character_registered.disconnect(_events.watch)
	Net.player_joined.disconnect(_on_player_joined)
	Game.match_state_changed.disconnect(_on_match_state)
	RenderingServer.frame_pre_draw.disconnect(_pump.on_draw_began)
	RenderingServer.frame_post_draw.disconnect(_pump.on_draw_ended)
	for c: Character in Game.characters:
		_events.unwatch(c)
	for marker: Node in _markers:
		if is_instance_valid(marker):
			marker.queue_free()
	_markers.clear()
	var frames: int = recorded_frames
	var seconds: float = recorded_sec
	fingerprint.ticks = _pump.get_ticks()
	_pump.queue_free()
	_pump = null
	recorded_frames = frames
	recorded_sec = seconds
	_session = null


## A match that is not measured must not pass for the one before it.
func forget() -> void:
	stop()
	recorded_frames = 0
	recorded_sec = 0.0
	file_path = ""


func has_data() -> bool:
	return recorded_frames > 0


## Ticks of the match that were played since `start`.
func get_played_ticks() -> int:
	return _pump.get_ticks() if _pump != null else fingerprint.ticks


## Milliseconds of all frames until now by Channel, then their draw calls, then how many frames.
func get_sums() -> PackedFloat64Array:
	return Perf.core.get_sums()


func _set_active(on: bool) -> void:
	set_process(on)
	set_physics_process(on)


func _add_nodes() -> void:
	const LAST: int = (1 << 31) - 1
	_pump = Native.make_node(&"NeonPerfPump")
	_pump.set_up(_viewport, Perf.choose, _sample, fingerprint.look, run_ended.emit)
	_pump.set_run(run_ticks, run_sec)
	run_ticks = 0
	run_sec = 0.0
	Game.match_state_changed.connect(_on_match_state)
	_on_match_state(Game.state)
	_place(_pump, -(1 << 31))
	apply_switches()
	var player: Node = _make_mark(PerfZones.Id.PLAYER, 0, false)
	var hud: Node = _make_mark(PerfZones.Id.HUD, 0, false)
	var others: Node = _make_mark(PerfZones.Id.OTHERS, 0, false)
	var last: Node = _make_mark(PerfZones.Id.DEFERRED, LAST, false, _pump)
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
	for mark: Node in [player, hud, others, world]:
		if mark.get_parent() == null:
			mark.free()
	add_child(_pump)
	# Brains and the player's input have -5 and less, characters 0, a net match sends at 100.
	var ours: Array[Node] = [_make_mark(PerfZones.Id.AVATARS, InView.AFTER_CAMERA, false), _make_mark(PerfZones.Id.ANIMATION, InView.AFTER_CAMERA + 1, false), last,
			_make_mark(PerfZones.Id.T_BOTS, -11, true), _make_mark(PerfZones.Id.T_POOLS if _session != null else PerfZones.Id.T_WORLD, -1, true), _make_mark(PerfZones.Id.T_SEND, 99, true), last_of_tick]
	for mark: Node in ours:
		add_child(mark)
		_markers.append(mark)


func _make_mark(begins: PerfZones.Id, priority: int, in_ticks: bool, pump: Node = null) -> Node:
	var mark: Node = Native.make_node(&"NeonPerfMark")
	mark.set_up(begins, in_ticks, pump)
	_place(mark, priority)
	return mark


func _place(node: Node, priority: int) -> void:
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	node.process_priority = priority
	node.process_physics_priority = priority


## What the helper thread has to know from the first frame on.
func _tell_all() -> void:
	Perf.core.tell(Told.SLOW_FRAME_MS, Perf.slow_frame_ms)
	Perf.core.tell(Told.SLOW_TICK_MS, Perf.slow_tick_ms)
	Perf.core.tell(Told.TRACE_FROM, Perf.trace_from)
	Perf.core.tell(Told.TRACE_SEC, Perf.trace_sec)
	Perf.core.tell(Told.TRACE_MOST, Perf.TRACE_ZONES)
	Perf.core.tell(Told.MAX_STEPS, Engine.max_physics_steps_per_frame)
	_tell_focus()


func _tell_focus() -> void:
	if recording and not is_basic:
		Perf.core.tell(Told.FOCUSED, float(_focused))
		Perf.core.tell(Told.UNWATCHED, float(UserSettings.is_unwatched()))


## The switches of `Perf` as they are now, from the next frame on.
func apply_switches() -> void:
	if not recording or is_basic:
		return
	Perf.core.tell(Told.SWITCHES, Perf.switches)
	_pump.set_switches(Perf.switches)
	_events.marking = Perf.switches & (Perf.Switch.SLOW | Perf.Switch.TRACE) != 0
	if _events.marking and _seen == null and _session != null and _session.level != null:
		_seen = FirstSeen.new(_session.level)
		_pump.set_after_scripts(_look_for_new)


# --- While it records ---------------------------------------------------------------------------

func _on_match_state(state: Game.MatchState) -> void:
	_pump.set_playing(state == Game.MatchState.PLAYING)


func _physics_process(_delta: float) -> void: # Only when basic.
	if not get_tree().paused and Game.state == Game.MatchState.PLAYING:
		fingerprint.add()


func _process(_delta: float) -> void: # Only when basic.
	var ms: float = _basic.add_frame(get_tree().paused, recorded_sec < OPENING_SEC)
	if ms <= 0.0:
		return
	if recorded_frames == 0 or int(recorded_sec) != int(recorded_sec + ms * 0.001):
		_sample()
	recorded_frames += 1
	recorded_sec += ms * 0.001
	if (run_ticks > 0 and fingerprint.ticks >= run_ticks) or (run_sec > 0.0 and recorded_sec >= run_sec):
		run_sec = 0.0
		run_ticks = 0
		run_ended.emit.call_deferred()


## In the first frame, and then once a second.
func _sample() -> void:
	if _load_began >= 0: # The first frame is drawn, with its shaders.
		load_ms = (Time.get_ticks_usec() - _load_began) / 1000.0
		_load_began = -1
	_samples += 1
	var pacing: int = int(UserSettings.is_unwatched())
	_vsync_modes[pacing] = DisplayServer.window_get_vsync_mode()
	_frame_limits[pacing] = Engine.max_fps
	_players_peak = maxi(_players_peak, Net.count_people())
	_alive_sum += PerfEvents.count_alive()
	if _session != null and _session.controller != null and _session.controller.third_person:
		_third_person_samples += 1
	_nodes_peak = maxf(_nodes_peak, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_video_peak = maxf(_video_peak, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	_texture_peak = maxf(_texture_peak, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	var look: int = 0 if _samples == 1 else 1
	_object_counts[look] = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	_objects_made[look] = _count_made()
	_sampled_at[look] = recorded_sec
	_navigation_sum += Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0
	for type: int in 3: # VIEWPORT_RENDER_INFO_TYPE_VISIBLE, _SHADOW, _CANVAS
		_split_sums[type] += RenderingServer.viewport_get_render_info(_viewport, type as RenderingServer.ViewportRenderInfoType,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)


## All objects ever made. The engine numbers them, and the number is in the upper bits of the id (core/object/object_id.h); no monitor tells, release or not.
static func _count_made() -> int:
	return (RefCounted.new().get_instance_id() >> 24) & 0x7fffffffff


func _on_player_joined(_info: PlayerInfo) -> void:
	_events.note(PerfEvents.Event.JOINED)


## What comes into the picture for the first time in this match. After the camera has moved.
func _look_for_new() -> void:
	for what: String in _seen.look(get_viewport()):
		_events.note_first(StringName("seen: " + what))


# --- Afterwards ---------------------------------------------------------------------------------

## Everything about the match as plain numbers and text, for `PerfReport`. May be called while it runs.
func snapshot() -> Dictionary:
	var info: Dictionary = _describe_session() if recording else session_info
	var told: Dictionary = _basic.get_match() if is_basic else Perf.core.get_match() if Perf.core != null else PerfBasic.new(_viewport).get_match()
	var banks: Array[PerfStats] = [PerfStats.from_table(CHANNELS, told.banks[0]), PerfStats.from_table(CHANNELS, told.banks[1])]
	var all_frames: int = banks[0].frames + banks[1].frames
	# A run too short to get past the opening is reported with what there is.
	var main: int = 1 if banks[1].frames > 0 else 0
	var ticks: int = 0
	for steps: int in told.step_counts.size():
		ticks += steps * told.step_counts[steps]
	var samples: float = maxf(1.0, _samples)
	var pacing: int = 1 if told.unwatched_frames * 2 > all_frames else 0
	var data: Dictionary = {
		"basic": is_basic,
		"match": info,
		"recorded_sec": told.recorded_sec, "began_sec": began_sec,
		"paused_frames": told.paused_frames,
		"unfocused_frames": told.unfocused_frames,
		"launch_ms": launch_ms,
		"load_ms": load_ms,
		"draw_ahead_ms": WarmUp.last_ms,
		"drawn": told.drawn_frames > 0,
		"main": _summarise(banks[main]),
		"opening": _summarise(banks[0]),
		"channels": _summarise_channels(banks[main]),
		"steps": Array(told.step_counts),
		"max_fps": _frame_limits[pacing],
		"vsync_mode": _vsync_modes[pacing],
		"unwatched_frames": told.unwatched_frames,
		"max_steps": Engine.max_physics_steps_per_frame,
		"max_step_hits": told.max_step_hits,
		"ticks": ticks,
		"slow": _get_slow(),
		"run": {"label": Perf.label, "seed": match_seed, "fingerprint": fingerprint.get_text(), "fingerprint_steps": Array(fingerprint.steps),
				"levels": "none, frames only" if is_basic else "coarse" + "".join(Array(Perf.get_switch_names()).map(func(n: String) -> String: return ", " + n))},
		"plugged": Array(told.plugged),
		"object_count": _object_counts[1], "objects_made_per_sec": (_objects_made[1] - _objects_made[0]) / maxf(1.0, _sampled_at[1] - _sampled_at[0]),
		"objects_grown": _object_counts[1] - _object_counts[0],
		"speed": _get_speed(banks[main], told.tick_counts[main]),
		"tick_rate": Engine.physics_ticks_per_second,
		"draw_calls": _view(told, 0, all_frames), "primitives": _view(told, 1, all_frames), "objects": _view(told, 2, all_frames),
		"calls_3d": _split_sums[0] / samples, "calls_shadow": _split_sums[1] / samples, "calls_2d": _split_sums[2] / samples,
		"alive": _alive_sum / samples,
		"navigation_ms": _navigation_sum / samples,
		"clock": {"samples": told.clock_samples, "mean": told.clock[0] / maxi(1, told.clock_samples), "lowest": told.clock[1], "highest": told.clock[2]},
		"nodes": _nodes_peak, "video_bytes": _video_peak, "texture_bytes": _texture_peak,
		"static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"by_load": _get_load_rows(told),
		"timeline": _get_timeline(told),
		"moments": _get_moments(told.moments[1], KEPT[1]), "opening_moments": _get_moments(told.moments[0], KEPT[0]),
	}
	if is_basic or Perf.core == null:
		data.merge({"zones": [], "counters": []})
		return data
	var tree: PerfTree = PerfTree.new(Perf.core)
	data.merge({
		"zones": tree.rows, "zone_scopes": {"ticks": tree.ticks, "sampled_ticks": tree.sampled_ticks, "frames": tree.frames, "sampled_frames": tree.sampled_frames},
		"tick_unnamed": tree.tick_unnamed, "frame_unnamed": tree.frame_unnamed,
		"counters": PerfCosts.get_counters(tree, float(Engine.physics_ticks_per_second)),
		"overhead": PerfCosts.get_overhead(tree, told),
	})
	return data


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
func _get_speed(stats: PerfStats, ticks: int) -> float:
	var due: float = stats.get_sum(Channel.FRAME) / 1000.0 * Engine.physics_ticks_per_second
	return minf(1.0, ticks / maxf(1.0, due))


func _view(told: Dictionary, index: int, frames: int) -> Dictionary:
	return {"mean": told.view_sums[index] / maxi(1, frames), "peak": told.view_peaks[index]}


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


func _get_load_rows(told: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row: int in LOAD_ROWS:
		var frames: int = told.load_frames[row]
		if frames > 0:
			rows.append({"from": row * LOAD_STEP, "frames": frames, "ms": told.load_sums[row * 3] / frames,
					"draw_cpu_ms": told.load_sums[row * 3 + 1] / frames, "gpu_ms": told.load_sums[row * 3 + 2] / frames})
	return rows


## One row for every `SLICE_SEC`: SLICE_FIELDS, times and draw calls as averages per frame.
func _get_timeline(told: Dictionary) -> Array[Array]:
	var rows: Array[Array] = []
	var fields: int = SLICE_FIELDS.size()
	var slices: PackedFloat64Array = told.slices
	for slice: int in mini(ceili(told.recorded_sec / SLICE_SEC), MAX_SLICES):
		var frames: float = slices[slice * fields]
		var row: Array = [int(frames)]
		for field: int in range(1, fields - 2):
			var value: float = slices[slice * fields + field]
			row.append(value if SLICE_FIELDS[field] == &"worst_ms" else value / maxf(1.0, frames))
		row.append(slices[slice * fields + 8] / maxf(1.0, slices[slice * fields + 9]))
		rows.append(row)
	if not rows.is_empty() and rows[-1][0] == 0: # The last frame ended just as the next slice began.
		rows.pop_back()
	return rows


## The longest first.
func _get_moments(kept: PackedFloat64Array, count: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var fields: int = MOMENT_FIELDS.size()
	for i: int in count:
		if kept[i * fields + 1] <= 0.0:
			continue
		var row: Dictionary = {}
		for field: int in fields:
			row[String(MOMENT_FIELDS[field])] = kept[i * fields + field]
		row["firsts"] = _events.get_firsts(int(row.tick), int(row.steps))
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.frame > b.frame)
	return rows


## The kept slow frames with their trees, the longest first. `slot`: the number that `Perf.core.make_trace` wants.
func _get_slow() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	if is_basic or Perf.core == null:
		return all
	var kept: Array[Dictionary] = Perf.core.get_slow()
	var nodes: Array = Perf.core.get_nodes()
	for slot: int in kept.size():
		var one: Dictionary = kept[slot]
		one["slot"] = slot
		one["ms"] = one.frames[-1].ms
		one["firsts"] = _events.get_firsts(one.tick, one.steps)
		for frame: Dictionary in one.frames:
			frame["places"] = PerfReportZones.to_tree(frame.places, nodes)
		all.append(one)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms)
	return all


## What lies beside a saved report: the slow frames and the trace for a trace viewer, the table of all frames. Returns the endings of those there are.
func store_beside(report: PerfReport) -> PackedStringArray:
	var stored: PackedStringArray = []
	if is_basic:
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

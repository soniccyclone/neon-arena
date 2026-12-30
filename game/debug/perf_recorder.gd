class_name PerfRecorder
extends Node
## Measures every match, in release builds too, and costs next to nothing: numbers go into arrays reserved beforehand, nothing is
## written to disk and no text is made while the match runs. `PerfReport` turns `snapshot()` into something to read.
##
## A frame is the time from one call of `_process` here to the next. This node runs first of all in every frame and tick, and three
## markers run at known points after it, so the stamps cut the whole frame into parts that add up to it:
##   scripts (own, others) | deferred | drawing | outside | ticks (bots, characters, engine)
## The engine's own monitors of script and physics time cannot do that: they hold the worst value of the last second, and what they
## call process time includes drawing and waiting for the screen.

## Milliseconds per frame. OWN_SCRIPTS to TICK_ENGINE add up to FRAME; the rest are sums or parts of those, or run at the same time.
enum Channel {
	FRAME,
	OWN_SCRIPTS, ## `_process` of the effects, the map, the player's character, viewmodel and HUD.
	OTHER_SCRIPTS, ## `_process` and animation trees of everybody else.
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
## What happened just before a long frame.
enum Event { SPAWN, DEATH, SHOCKWAVE }

const CHANNELS: int = 13
## The first seconds are kept apart: shaders are compiled when something is first seen.
const OPENING_SEC: float = 5.0
const SLICE_SEC: float = 5.0
const MAX_SLICES: int = 360
const SLICE_FIELDS: Array[StringName] = [&"frames", &"ms", &"worst_ms", &"scripts_ms", &"physics_ms", &"draw_ms", &"gpu_ms", &"draw_calls"]
## Longest frames kept, of the opening and of the rest.
const KEPT: Array[int] = [4, 8]
const MOMENT_FIELDS: Array[StringName] = [&"at", &"frame", &"scripts", &"deferred", &"physics", &"draw", &"outside", &"gpu", &"steps",
		&"draw_calls", &"primitives", &"alive", &"events", &"tick"]
## An event counts for a frame this many ticks later.
const EVENT_TICKS: int = 6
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
var paused_frames: int = 0
var unfocused_frames: int = 0
## Drawn while `UserSettings` had lifted vsync for a net match in the background.
var unwatched_frames: int = 0
## Milliseconds, -1 = not measured.
var launch_ms: float = -1.0
var load_ms: float = -1.0

var _session: MatchSession
var _markers: Array[Node] = []
var _viewport: RID
var _focused: bool = true
var _load_began: int = -1

# Stamps, microseconds.
var _frame_began: int = -1
var _others_began: int = 0
var _scripts_ended: int = 0
var _draw_began: int = 0
var _draw_ended: int = 0
var _ticks_began: int = 0
var _tick_began: int = 0
var _bots_ended: int = 0
var _tick_scripts_ended: int = 0
# Sums over the ticks of a frame, microseconds.
var _steps: int = 0
var _bots_usec: int = 0
var _characters_usec: int = 0
var _engine_usec: int = 0

var _drawn_frames: int = 0
var _step_counts: PackedInt32Array = []
## By bank, like `banks`.
var _tick_counts: PackedInt32Array = [0, 0]
var _max_step_hits: int = 0
var _slices: PackedFloat64Array = []
var _moments: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
var _shortest_kept: PackedFloat64Array = [0.0, 0.0]
var _event_ticks: PackedInt64Array = [-1000, -1000, -1000]
## What was seen for the first time in this match, "smg shot" for instance, and in which tick. The driver may compile shaders then.
var _firsts: Dictionary[StringName, int] = {}
var _weapons_fired: Dictionary[StringName, bool] = {}
var _weapons_swung: Dictionary[StringName, bool] = {}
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
## Draw calls of the 3D view, its shadows and the 2D layer.
var _split_sums: PackedFloat64Array = [0.0, 0.0, 0.0]


class OthersMarker extends Node:
	var recorder: PerfRecorder

	func _process(_delta: float) -> void:
		recorder._others_began = Time.get_ticks_usec()


class BotsMarker extends Node:
	var recorder: PerfRecorder

	func _physics_process(_delta: float) -> void:
		recorder._bots_ended = Time.get_ticks_usec()


class LastMarker extends Node:
	var recorder: PerfRecorder

	func _process(_delta: float) -> void:
		recorder._scripts_ended = Time.get_ticks_usec()

	func _physics_process(_delta: float) -> void:
		recorder._end_tick_scripts()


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
	_step_counts.fill(0)
	_tick_counts.fill(0)
	_firsts.clear()
	_weapons_fired.clear()
	_weapons_swung.clear()
	_load_frames.fill(0)
	_event_ticks.fill(-1000)
	TickCost.clear()
	file_path = ""
	recorded_sec = 0.0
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
	_frame_began = -1
	_clear_ticks()
	_add_markers()
	for c: Character in Game.characters:
		_watch(c)
	Game.character_registered.connect(_watch)
	RenderingServer.frame_pre_draw.connect(_on_draw_began)
	RenderingServer.frame_post_draw.connect(_on_draw_ended)
	RenderingServer.viewport_set_measure_render_time(_viewport, true)
	recording = true
	_set_active(true)


func stop() -> void:
	if not recording:
		return
	recording = false
	TickCost.on = false
	_set_active(false)
	session_info = _describe_session()
	RenderingServer.viewport_set_measure_render_time(_viewport, false)
	RenderingServer.frame_pre_draw.disconnect(_on_draw_began)
	RenderingServer.frame_post_draw.disconnect(_on_draw_ended)
	Game.character_registered.disconnect(_watch)
	for c: Character in Game.characters:
		if c.died.is_connected(_on_death):
			c.died.disconnect(_on_death)
			c.respawned.disconnect(_on_spawn)
			c.shockwave_released.disconnect(_on_shockwave)
			c.fired.disconnect(_on_fired)
			c.melee_swung.disconnect(_on_swung)
	for marker: Node in _markers:
		marker.queue_free()
	_markers.clear()
	_session = null


func has_data() -> bool:
	return banks[0].frames + banks[1].frames > 0


func _set_active(on: bool) -> void:
	set_process(on)
	set_physics_process(on)


func _add_markers() -> void:
	var others: OthersMarker = OthersMarker.new()
	var bots: BotsMarker = BotsMarker.new()
	var last: LastMarker = LastMarker.new()
	others.recorder = self
	bots.recorder = self
	last.recorder = self
	bots.process_physics_priority = -1 # Brains and the player's input have -5 and less, characters 0.
	last.process_priority = (1 << 31) - 1
	last.process_physics_priority = (1 << 31) - 1
	_markers = [others, bots, last]
	for marker: Node in _markers:
		marker.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(bots)
	add_child(last)
	# Nodes of the same priority run in the order of the tree, and the player's character comes before all others.
	_session.add_child(others)
	if _session.player != null:
		_session.move_child(others, _session.player.get_index() + 1)


# --- Every tick and frame -----------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _steps == 0:
		_ticks_began = now
	else:
		_engine_usec += now - _tick_scripts_ended
	_steps += 1
	_tick_began = now
	TickCost.on = Engine.get_physics_frames() % TickCost.EVERY == 0
	TickCost.ticks += int(TickCost.on)


func _end_tick_scripts() -> void:
	_tick_scripts_ended = Time.get_ticks_usec()
	_bots_usec += _bots_ended - _tick_began
	_characters_usec += _tick_scripts_ended - _bots_ended


func _on_draw_began() -> void:
	_draw_began = Time.get_ticks_usec()


func _on_draw_ended() -> void:
	_draw_ended = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if get_tree().paused:
		paused_frames += 1
		_frame_began = -1
	elif _frame_began >= 0:
		_measure(now)
		_record()
		if _load_began >= 0: # The first frame is drawn, with its shaders.
			load_ms = (now - _load_began) / 1000.0
			_load_began = -1
	if not get_tree().paused:
		_frame_began = now
	_clear_ticks()
	if run_sec > 0.0 and recorded_sec >= run_sec:
		run_sec = 0.0
		run_ended.emit.call_deferred()


func _clear_ticks() -> void:
	_steps = 0
	_bots_usec = 0
	_characters_usec = 0
	_engine_usec = 0


## Fills `values` for the frame that ends now.
func _measure(now: int) -> void:
	var ticks_began: int = now
	if _steps > 0:
		_engine_usec += now - _tick_scripts_ended
		ticks_began = _ticks_began
	values[Channel.FRAME] = (now - _frame_began) * 0.001
	values[Channel.OWN_SCRIPTS] = (_others_began - _frame_began) * 0.001
	values[Channel.OTHER_SCRIPTS] = (_scripts_ended - _others_began) * 0.001
	if _draw_began >= _frame_began:
		_drawn_frames += 1
		values[Channel.DEFERRED] = (_draw_began - _scripts_ended) * 0.001
		values[Channel.DRAW] = (_draw_ended - _draw_began) * 0.001
		values[Channel.OUTSIDE] = (ticks_began - _draw_ended) * 0.001
	else: # Nothing was drawn, so there is no telling where the deferred part ends.
		values[Channel.DEFERRED] = 0.0
		values[Channel.DRAW] = 0.0
		values[Channel.OUTSIDE] = (ticks_began - _scripts_ended) * 0.001
	values[Channel.TICK_BOTS] = _bots_usec * 0.001
	values[Channel.TICK_CHARACTERS] = _characters_usec * 0.001
	values[Channel.TICK_ENGINE] = _engine_usec * 0.001
	values[Channel.PHYSICS] = (now - ticks_began) * 0.001
	# These three are about a frame or two ago.
	values[Channel.DRAW_SETUP] = RenderingServer.get_frame_setup_time_cpu()
	values[Channel.DRAW_CPU] = RenderingServer.viewport_get_measured_render_time_cpu(_viewport)
	values[Channel.GPU] = RenderingServer.viewport_get_measured_render_time_gpu(_viewport)


func _record() -> void:
	var ms: float = values[Channel.FRAME]
	var bank: int = 0 if recorded_sec < OPENING_SEC else 1
	banks[bank].add(values)
	_step_counts[mini(_steps, MAX_STEPS)] += 1
	_tick_counts[bank] += _steps
	if _steps >= Engine.max_physics_steps_per_frame:
		_max_step_hits += 1
	if not _focused:
		unfocused_frames += 1
	if UserSettings.is_unwatched():
		unwatched_frames += 1

	var calls: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives: float = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var objects: float = Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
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
	var events: int = 0
	for event: int in _event_ticks.size():
		if Engine.get_physics_frames() - _event_ticks[event] <= EVENT_TICKS + _steps:
			events |= 1 << event
	kept[at + 12] = events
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


func _count_alive() -> void:
	_alive = 0
	for c: Character in Game.characters:
		if c.alive:
			_alive += 1


# --- Events -------------------------------------------------------------------------------------

func _watch(c: Character) -> void:
	if c.died.is_connected(_on_death):
		return
	c.died.connect(_on_death)
	c.respawned.connect(_on_spawn)
	c.shockwave_released.connect(_on_shockwave)
	c.fired.connect(_on_fired)
	c.melee_swung.connect(_on_swung)


func _on_spawn() -> void:
	_event_ticks[Event.SPAWN] = Engine.get_physics_frames()


func _on_death(_killer: Character, _weapon_id: StringName, _headshot: bool) -> void:
	_event_ticks[Event.DEATH] = Engine.get_physics_frames()
	if not _firsts.has(&"death"):
		_firsts[&"death"] = Engine.get_physics_frames()


func _on_shockwave(_weapon: WeaponInstance, _centre: Vector3, _victims: Array[Character]) -> void:
	_event_ticks[Event.SHOCKWAVE] = Engine.get_physics_frames()


func _on_fired(weapon: WeaponInstance, _shot: ShotResult) -> void:
	if not _weapons_fired.has(weapon.def.id):
		_weapons_fired[weapon.def.id] = true
		_firsts[StringName("%s shot" % weapon.def.id)] = Engine.get_physics_frames()


func _on_swung(weapon: WeaponInstance) -> void:
	if not _weapons_swung.has(weapon.def.id):
		_weapons_swung[weapon.def.id] = true
		_firsts[StringName("%s swing" % weapon.def.id)] = Engine.get_physics_frames()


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
		"tick_parts": TickCost.get_parts(),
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
		for field: int in range(1, fields):
			var value: float = _slices[slice * fields + field]
			row.append(value if SLICE_FIELDS[field] == &"worst_ms" else value / maxf(1.0, frames))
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
		row["firsts"] = []
		for what: StringName in _firsts:
			var ago: float = row.tick - _firsts[what]
			if ago >= 0.0 and ago <= EVENT_TICKS + row.steps:
				row["firsts"].append(String(what))
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.frame > b.frame)
	return rows
